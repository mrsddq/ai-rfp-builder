"""
PII Detection and Redaction module using Microsoft Presidio.

Focuses on Indian PII types including Aadhaar, PAN, phone numbers,
email addresses, passport numbers, and IFSC codes.
"""

from __future__ import annotations

import hashlib
import re
import threading
from typing import List, Optional, Sequence

import structlog
from pydantic import Field
from pydantic_settings import BaseSettings
from presidio_analyzer import (
    AnalyzerEngine,
    PatternRecognizer,
    Pattern,
    RecognizerResult,
)
from presidio_analyzer.nlp_engine import NlpEngineProvider
from presidio_anonymizer import AnonymizerEngine
from presidio_anonymizer.entities import OperatorConfig

logger = structlog.get_logger(__name__)


# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------


class PIIConfig(BaseSettings):
    """Configuration for the Indian PII Detector.

    Values can be overridden via environment variables prefixed with ``PII_``.
    """

    score_threshold: float = Field(
        default=0.4,
        description="Minimum confidence score to consider a detection valid.",
    )
    default_language: str = Field(
        default="en",
        description="Default language for analysis.",
    )
    default_redaction_strategy: str = Field(
        default="replace",
        description="Default redaction strategy: replace, mask, or hash.",
    )
    mask_char: str = Field(
        default="*",
        description="Character used for masking.",
    )
    mask_chars_from_end: int = Field(
        default=0,
        description="Number of characters to leave unmasked from the end.",
    )
    supported_entities: List[str] = Field(
        default=[
            "IN_AADHAAR",
            "IN_PAN",
            "IN_PHONE",
            "EMAIL_ADDRESS",
            "IN_PASSPORT",
            "IN_IFSC",
        ],
        description="List of entity types to detect by default.",
    )

    model_config = {"env_prefix": "PII_"}


# ---------------------------------------------------------------------------
# Custom Recognizers for Indian PII
# ---------------------------------------------------------------------------


class AadhaarRecognizer(PatternRecognizer):
    """Recognizer for Indian Aadhaar numbers.

    Aadhaar is a 12-digit number, often formatted as XXXX XXXX XXXX or
    XXXX-XXXX-XXXX. The first digit is never 0 or 1. Validates using the
    Verhoeff checksum algorithm.
    """

    # Verhoeff tables for checksum validation
    _VERHOEFF_D = [
        [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
        [1, 2, 3, 4, 0, 6, 7, 8, 9, 5],
        [2, 3, 4, 0, 1, 7, 8, 9, 5, 6],
        [3, 4, 0, 1, 2, 8, 9, 5, 6, 7],
        [4, 0, 1, 2, 3, 9, 5, 6, 7, 8],
        [5, 9, 8, 7, 6, 0, 4, 3, 2, 1],
        [6, 5, 9, 8, 7, 1, 0, 4, 3, 2],
        [7, 6, 5, 9, 8, 2, 1, 0, 4, 3],
        [8, 7, 6, 5, 9, 3, 2, 1, 0, 4],
        [9, 8, 7, 6, 5, 4, 3, 2, 1, 0],
    ]

    _VERHOEFF_P = [
        [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
        [1, 5, 7, 6, 2, 8, 3, 0, 9, 4],
        [5, 8, 0, 3, 7, 9, 6, 1, 4, 2],
        [8, 9, 1, 6, 0, 4, 3, 5, 2, 7],
        [9, 4, 5, 3, 1, 2, 6, 8, 7, 0],
        [4, 2, 8, 6, 5, 7, 3, 9, 0, 1],
        [2, 7, 9, 3, 8, 0, 6, 4, 1, 5],
        [7, 0, 4, 6, 9, 1, 3, 2, 5, 8],
    ]

    def __init__(self) -> None:
        patterns = [
            Pattern(
                name="aadhaar_spaced",
                regex=r"\b[2-9]\d{3}\s\d{4}\s\d{4}\b",
                score=0.7,
            ),
            Pattern(
                name="aadhaar_hyphenated",
                regex=r"\b[2-9]\d{3}-\d{4}-\d{4}\b",
                score=0.7,
            ),
            Pattern(
                name="aadhaar_plain",
                regex=r"\b[2-9]\d{11}\b",
                score=0.5,
            ),
        ]
        super().__init__(
            supported_entity="IN_AADHAAR",
            patterns=patterns,
            name="IndianAadhaarRecognizer",
            supported_language="en",
        )

    def validate_result(self, pattern_text: str) -> Optional[bool]:
        """Validate Aadhaar number using Verhoeff checksum."""
        digits = re.sub(r"[\s\-]", "", pattern_text)
        if len(digits) != 12 or not digits.isdigit():
            return False
        return self._verhoeff_checksum(digits)

    @classmethod
    def _verhoeff_checksum(cls, number: str) -> bool:
        """Validate a number string using the Verhoeff algorithm."""
        c = 0
        reversed_digits = [int(d) for d in reversed(number)]
        for i, digit in enumerate(reversed_digits):
            c = cls._VERHOEFF_D[c][cls._VERHOEFF_P[i % 8][digit]]
        return c == 0


class PANRecognizer(PatternRecognizer):
    """Recognizer for Indian PAN (Permanent Account Number).

    PAN format: ABCDE1234F
    - First 3 characters: alphabetic (AAA-ZZZ)
    - 4th character: entity type (C, P, H, F, A, T, B, L, J, G)
    - 5th character: first letter of surname/name
    - Next 4 characters: digits (0001-9999)
    - Last character: alphabetic check digit
    """

    def __init__(self) -> None:
        patterns = [
            Pattern(
                name="pan_standard",
                regex=r"\b[A-Z]{3}[CPHFATBLJG][A-Z]\d{4}[A-Z]\b",
                score=0.85,
            ),
        ]
        super().__init__(
            supported_entity="IN_PAN",
            patterns=patterns,
            name="IndianPANRecognizer",
            supported_language="en",
        )


class IndianPhoneRecognizer(PatternRecognizer):
    """Recognizer for Indian phone numbers.

    Supports formats:
    - +91 XXXXX XXXXX
    - +91-XXXXX-XXXXX
    - 91XXXXXXXXXX
    - 0XXXXXXXXXX (with STD code)
    - XXXXXXXXXX (10-digit mobile starting with 6-9)
    """

    def __init__(self) -> None:
        patterns = [
            Pattern(
                name="phone_with_country_code",
                regex=r"\b(?:\+91[\s\-]?)?[6-9]\d{4}[\s\-]?\d{5}\b",
                score=0.7,
            ),
            Pattern(
                name="phone_with_zero_prefix",
                regex=r"\b0[6-9]\d{9}\b",
                score=0.6,
            ),
            Pattern(
                name="phone_intl_format",
                regex=r"\b91[6-9]\d{9}\b",
                score=0.6,
            ),
        ]
        super().__init__(
            supported_entity="IN_PHONE",
            patterns=patterns,
            name="IndianPhoneRecognizer",
            supported_language="en",
        )


class IndianPassportRecognizer(PatternRecognizer):
    """Recognizer for Indian passport numbers.

    Format: One letter followed by 7 digits (e.g., J8369854).
    The letter indicates the passport office type.
    """

    def __init__(self) -> None:
        patterns = [
            Pattern(
                name="passport_standard",
                regex=r"\b[A-Z][0-9]{7}\b",
                score=0.4,
            ),
            Pattern(
                name="passport_with_context",
                regex=r"(?i)(?:passport\s*(?:no|number|#)?[\s:.\-]*)[A-Z][0-9]{7}\b",
                score=0.85,
            ),
        ]
        super().__init__(
            supported_entity="IN_PASSPORT",
            patterns=patterns,
            name="IndianPassportRecognizer",
            supported_language="en",
        )


class IFSCRecognizer(PatternRecognizer):
    """Recognizer for Indian IFSC (Indian Financial System Code).

    Format: 4 letters (bank code) + 0 + 6 alphanumeric characters (branch code).
    Example: SBIN0001234
    """

    def __init__(self) -> None:
        patterns = [
            Pattern(
                name="ifsc_standard",
                regex=r"\b[A-Z]{4}0[A-Z0-9]{6}\b",
                score=0.75,
            ),
        ]
        super().__init__(
            supported_entity="IN_IFSC",
            patterns=patterns,
            name="IndianIFSCRecognizer",
            supported_language="en",
        )


# ---------------------------------------------------------------------------
# Detection Result
# ---------------------------------------------------------------------------


class PIIDetection:
    """Represents a single PII detection result."""

    __slots__ = ("entity_type", "start", "end", "score", "text")

    def __init__(
        self,
        entity_type: str,
        start: int,
        end: int,
        score: float,
        text: str,
    ) -> None:
        self.entity_type = entity_type
        self.start = start
        self.end = end
        self.score = score
        self.text = text

    def to_dict(self) -> dict:
        """Serialize detection to a dictionary."""
        return {
            "entity_type": self.entity_type,
            "start": self.start,
            "end": self.end,
            "score": self.score,
            "text": self.text,
        }

    def __repr__(self) -> str:
        return (
            f"PIIDetection(entity_type={self.entity_type!r}, "
            f"start={self.start}, end={self.end}, "
            f"score={self.score:.2f})"
        )


# ---------------------------------------------------------------------------
# Main Detector Class
# ---------------------------------------------------------------------------


class IndianPIIDetector:
    """Production-quality PII detection and redaction engine for Indian entities.

    This class provides thread-safe PII detection and redaction capabilities
    using Microsoft Presidio with custom recognizers for Indian PII types.

    Usage::

        detector = IndianPIIDetector()
        results = detector.detect("My Aadhaar is 2345 6789 0123")
        redacted = detector.redact("My PAN is ABCPD1234E")

    Args:
        config: Optional PIIConfig instance. If not provided, configuration
            is loaded from environment variables.
    """

    def __init__(self, config: Optional[PIIConfig] = None) -> None:
        self._config = config or PIIConfig()
        self._lock = threading.Lock()
        self._log = logger.bind(component="IndianPIIDetector")

        self._analyzer = self._build_analyzer()
        self._anonymizer = AnonymizerEngine()

        self._log.info(
            "pii_detector_initialized",
            supported_entities=self._config.supported_entities,
            score_threshold=self._config.score_threshold,
        )

    def _build_analyzer(self) -> AnalyzerEngine:
        """Build and configure the Presidio AnalyzerEngine with custom recognizers."""
        provider = NlpEngineProvider(nlp_configuration={
            "nlp_engine_name": "spacy",
            "models": [{"lang_code": "en", "model_name": "en_core_web_sm"}],
        })
        nlp_engine = provider.create_engine()

        analyzer = AnalyzerEngine(
            nlp_engine=nlp_engine,
            supported_languages=["en"],
        )

        # Register custom Indian recognizers
        custom_recognizers = [
            AadhaarRecognizer(),
            PANRecognizer(),
            IndianPhoneRecognizer(),
            IndianPassportRecognizer(),
            IFSCRecognizer(),
        ]

        for recognizer in custom_recognizers:
            analyzer.registry.add_recognizer(recognizer)
            self._log.debug(
                "recognizer_registered",
                recognizer=recognizer.name,
                entity=recognizer.supported_entities,
            )

        return analyzer

    def detect(
        self,
        text: str,
        entities: Optional[Sequence[str]] = None,
        language: str = "en",
    ) -> List[PIIDetection]:
        """Detect PII entities in the given text.

        Args:
            text: The input text to analyze.
            entities: Optional list of entity types to detect. If None,
                all configured entities are used.
            language: Language code for analysis. Defaults to "en".

        Returns:
            List of PIIDetection objects sorted by position (start offset).

        Raises:
            ValueError: If text is empty or None.
        """
        if not text:
            raise ValueError("Input text must be a non-empty string.")

        target_entities = list(entities) if entities else self._config.supported_entities

        self._log.debug(
            "detecting_pii",
            text_length=len(text),
            entities=target_entities,
            language=language,
        )

        with self._lock:
            results: List[RecognizerResult] = self._analyzer.analyze(
                text=text,
                entities=target_entities,
                language=language,
                score_threshold=self._config.score_threshold,
            )

        detections = [
            PIIDetection(
                entity_type=r.entity_type,
                start=r.start,
                end=r.end,
                score=r.score,
                text=text[r.start : r.end],
            )
            for r in results
        ]

        # Sort by position
        detections.sort(key=lambda d: d.start)

        self._log.info(
            "pii_detected",
            count=len(detections),
            entities_found=[d.entity_type for d in detections],
        )

        return detections

    def redact(
        self,
        text: str,
        entities: Optional[Sequence[str]] = None,
        strategy: str = "replace",
    ) -> str:
        """Redact PII from the given text.

        Args:
            text: The input text to redact.
            entities: Optional list of entity types to redact. If None,
                all configured entities are used.
            strategy: Redaction strategy. One of:
                - "replace": Replace with entity type label (e.g., <IN_AADHAAR>).
                - "mask": Replace characters with mask_char from config.
                - "hash": Replace with SHA-256 hash of the detected text.

        Returns:
            The text with detected PII entities redacted.

        Raises:
            ValueError: If text is empty or strategy is invalid.
        """
        if not text:
            raise ValueError("Input text must be a non-empty string.")

        valid_strategies = {"replace", "mask", "hash"}
        if strategy not in valid_strategies:
            raise ValueError(
                f"Invalid redaction strategy '{strategy}'. "
                f"Must be one of: {valid_strategies}"
            )

        target_entities = list(entities) if entities else self._config.supported_entities

        self._log.debug(
            "redacting_pii",
            text_length=len(text),
            strategy=strategy,
            entities=target_entities,
        )

        with self._lock:
            analyzer_results = self._analyzer.analyze(
                text=text,
                entities=target_entities,
                language=self._config.default_language,
                score_threshold=self._config.score_threshold,
            )

        if not analyzer_results:
            return text

        operators = self._build_operators(strategy, analyzer_results, text)

        anonymized_result = self._anonymizer.anonymize(
            text=text,
            analyzer_results=analyzer_results,
            operators=operators,
        )

        self._log.info(
            "pii_redacted",
            detections_count=len(analyzer_results),
            strategy=strategy,
        )

        return anonymized_result.text

    def _build_operators(
        self,
        strategy: str,
        analyzer_results: List[RecognizerResult],
        text: str,
    ) -> dict:
        """Build anonymizer operator configurations based on the strategy."""
        if strategy == "replace":
            return {
                "DEFAULT": OperatorConfig(
                    "replace", {"new_value": "<REDACTED>"}
                ),
                **{
                    result.entity_type: OperatorConfig(
                        "replace",
                        {"new_value": f"<{result.entity_type}>"},
                    )
                    for result in analyzer_results
                },
            }
        elif strategy == "mask":
            return {
                "DEFAULT": OperatorConfig(
                    "mask",
                    {
                        "type": "mask",
                        "masking_char": self._config.mask_char,
                        "chars_to_mask": 100,
                        "from_end": False,
                    },
                ),
            }
        elif strategy == "hash":
            return {
                "DEFAULT": OperatorConfig("hash", {"hash_type": "sha256"}),
            }
        else:
            return {"DEFAULT": OperatorConfig("replace", {"new_value": "<REDACTED>"})}

    def batch_detect(
        self,
        texts: Sequence[str],
        entities: Optional[Sequence[str]] = None,
        language: str = "en",
    ) -> List[List[PIIDetection]]:
        """Detect PII in multiple texts.

        Args:
            texts: Sequence of texts to analyze.
            entities: Optional list of entity types to detect.
            language: Language code for analysis.

        Returns:
            List of detection result lists, one per input text.

        Raises:
            ValueError: If texts is empty.
        """
        if not texts:
            raise ValueError("Input texts must be a non-empty sequence.")

        self._log.info("batch_detect_started", batch_size=len(texts))

        results = []
        for i, text in enumerate(texts):
            try:
                detections = self.detect(text, entities=entities, language=language)
                results.append(detections)
            except ValueError:
                self._log.warning("batch_detect_skipped_empty", index=i)
                results.append([])

        self._log.info(
            "batch_detect_completed",
            batch_size=len(texts),
            total_detections=sum(len(r) for r in results),
        )

        return results

    def batch_redact(
        self,
        texts: Sequence[str],
        entities: Optional[Sequence[str]] = None,
        strategy: Optional[str] = None,
    ) -> List[str]:
        """Redact PII from multiple texts.

        Args:
            texts: Sequence of texts to redact.
            entities: Optional list of entity types to redact.
            strategy: Redaction strategy. If None, uses the configured default.

        Returns:
            List of redacted texts, one per input text.

        Raises:
            ValueError: If texts is empty.
        """
        if not texts:
            raise ValueError("Input texts must be a non-empty sequence.")

        redaction_strategy = strategy or self._config.default_redaction_strategy

        self._log.info(
            "batch_redact_started",
            batch_size=len(texts),
            strategy=redaction_strategy,
        )

        results = []
        for i, text in enumerate(texts):
            try:
                redacted = self.redact(
                    text, entities=entities, strategy=redaction_strategy
                )
                results.append(redacted)
            except ValueError:
                self._log.warning("batch_redact_skipped_empty", index=i)
                results.append("")

        self._log.info("batch_redact_completed", batch_size=len(texts))

        return results

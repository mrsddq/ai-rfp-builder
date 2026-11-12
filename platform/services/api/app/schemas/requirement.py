"""Step 4 read/write models."""

from __future__ import annotations

import uuid
from datetime import datetime
from typing import Any

from pydantic import Field, computed_field, model_validator

from app.schemas.base import ORMModel, StrictModel


class RequirementQuestionRead(ORMModel):
    id: uuid.UUID
    round_number: int
    sequence: int
    question_text: str
    help_text: str | None
    suggested_options: list[Any] | None
    answer_text: str | None
    selected_option: str | None
    answered_at: datetime | None


class RequirementProgressRead(ORMModel):
    """Backs the "Question 1/8" counter and the transcript.

    ``total`` is computed from the list, never stored: the guidance text says the AI
    may recalibrate and add questions, so any persisted total is wrong the moment it
    does.
    """

    questions: list[RequirementQuestionRead] = Field(default_factory=list)

    @computed_field  # type: ignore[prop-decorator]
    @property
    def total(self) -> int:
        return len(self.questions)

    @computed_field  # type: ignore[prop-decorator]
    @property
    def answered(self) -> int:
        return sum(1 for q in self.questions if q.answered_at is not None)


class RequirementAnswer(StrictModel):
    """Answering one question: either tap a chip or type freely, not both."""

    answer_text: str | None = None
    selected_option: str | None = None

    @model_validator(mode="after")
    def _one_of(self) -> RequirementAnswer:
        if self.answer_text is None and self.selected_option is None:
            raise ValueError("Provide answer_text or selected_option.")
        if self.answer_text is not None and self.selected_option is not None:
            raise ValueError("Provide answer_text or selected_option, not both.")
        return self

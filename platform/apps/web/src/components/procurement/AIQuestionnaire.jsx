import { useEffect, useRef, useState } from "react";
import ChatIcon from "../../assets/icon/chat-icon.svg";
// import "./AIQuestionnaire.css";

function AIQuestionnaire({
  questions = [],
  initialAnswers = {},
  onAnswerChange,
}) {
  const [currentIndex, setCurrentIndex] = useState(0);
  const [answers, setAnswers] = useState(initialAnswers);
  const [currentSelection, setCurrentSelection] = useState(null);
  const [otherAnswer, setOtherAnswer] = useState("");
  const [textAnswer, setTextAnswer] = useState("");
  const chatBodyRef = useRef(null);

  const currentQuestion = questions[currentIndex];

  // Scroll chat to latest message
  useEffect(() => {
    if (!chatBodyRef.current) {
      return;
    }

    chatBodyRef.current.scrollTo({
      top: chatBodyRef.current.scrollHeight,
      behavior: "smooth",
    });
  }, [currentIndex, answers]);

  // Automatically move through INFO messages
  useEffect(() => {
    if (
      currentQuestion?.type !== "info" ||
      currentIndex >= questions.length - 1
    ) {
      return;
    }
    const timer = setTimeout(() => {
      setCurrentIndex((previousIndex) => previousIndex + 1);
    }, 500);
    return () => clearTimeout(timer);
  }, [currentQuestion, currentIndex, questions.length]);

  //    No questions

  if (!questions.length) {
    return (
      <div className="ux4g-p-l ux4g-text-center">
        <p className="ux4g-mb-none ux4g-text-neutral-secondary">
          No questions available.
        </p>
      </div>
    );
  }

  //    Save answer

  const saveAnswer = (question, answerValue, answerLabel, other = "") => {
    const answer = {
      questionId: question.id,
      type: question.type,
      value: answerValue,
      label: answerLabel,
      other,
    };

    setAnswers((previousAnswers) => ({
      ...previousAnswers,
      [question.id]: answer,
    }));

    onAnswerChange?.(answer);

    if (currentIndex < questions.length - 1) {
      setCurrentIndex((previousIndex) => previousIndex + 1);
    }

    setCurrentSelection(null);
    setOtherAnswer("");
    setTextAnswer("");
  };

  //    SINGLE CHOICE
  const handleSingleChoice = (option) => {
    if (!currentQuestion) {
      return;
    }

    saveAnswer(currentQuestion, option.id, option.label);
  };

  //    MULTI CHOICE
  const handleMultiChoice = (option) => {
    setCurrentSelection((previousSelection) => {
      const currentValues = Array.isArray(previousSelection)
        ? previousSelection
        : [];

      const alreadySelected = currentValues.some(
        (item) => item.id === option.id,
      );

      if (alreadySelected) {
        return currentValues.filter((item) => item.id !== option.id);
      }

      return [...currentValues, option];
    });
  };

  //    MULTI CHOICE SUBMIT
  const submitMultiChoice = () => {
    if (!Array.isArray(currentSelection) || currentSelection.length === 0) {
      return;
    }

    const selectedOptions = [...currentSelection];
    /*
     * Add "Other" answer if entered
     */
    if (otherAnswer.trim()) {
      selectedOptions.push({
        id: "other",
        label: otherAnswer.trim(),
      });
    }
    saveAnswer(
      currentQuestion,
      selectedOptions.map((item) => item.id),
      selectedOptions.map((item) => item.label),
      otherAnswer.trim(),
    );
  };

  //    TEXT SUBMIT

  const submitTextAnswer = () => {
    const value = textAnswer.trim();

    if (!value || !currentQuestion) {
      return;
    }

    saveAnswer(currentQuestion, value, value);
  };

  //    Render question controls

  const renderQuestionControls = (
    question,
    answer = null,
    readOnly = false,
  ) => {
    //  * INFO
    if (question.type === "info") {
      return null;
    }

    //  * SINGLE CHOICE
    if (question.type === "single_choice") {
      const selectedValue = readOnly ? answer?.value : currentSelection?.id;

      return (
        <div className="ux4g-d-flex ux4g-flex-row ux4g-wrap ux4g-inline-gap-m">
          {question.options?.map((option) => {
            const selected = selectedValue === option.id;

            return (
              <button
                type="button"
                key={option.id}
                className={
                  `ux4g-btn ux4g-btn-sm ${selected
                    ? "ux4g-btn-tonal-primary"
                    : "ux4g-btn-outline-neutral"}`
                }
                onClick={() => {
                  if (!readOnly) {
                    handleSingleChoice(option);
                  }
                }}
                disabled={readOnly}
                aria-pressed={selected}
              >
                {option.label}
              </button>
            );
          })}
        </div>
      );
    }

    //  * MULTI CHOICE
    if (question.type === "multi_choice") {
      const selectedValues = readOnly
        ? Array.isArray(answer?.value)
          ? answer.value
          : []
        : Array.isArray(currentSelection)
          ? currentSelection.map((item) => item.id)
          : [];

      return (
        <div className="ux4g-d-flex ux4g-flex-col ux4g-stack-gap-xs">
          {question.options?.map((option) => {
            const selected = selectedValues.includes(option.id);

            return (
              <label className="ux4g-checkbox ux4g-checkbox-sm" key={option.id}>
                <input
                  className="ux4g-checkbox-input"
                  type="checkbox"
                  checked={selected}
                  disabled={readOnly}
                  onChange={() => {
                    if (!readOnly) {
                      handleMultiChoice(option);
                    }
                  }}
                />
                <div className="ux4g-checkbox-control">
                  <span className="ux4g-checkmark"></span>
                </div>
                <div className="ux4g-checkbox-content ux4g-ml-2xs">
                  <div className="ux4g-checkbox-header">
                    <span className="ux4g-checkbox-label">{option.label}</span>
                  </div>
                </div>
              </label>
            );
          })}

          {/* Other answer */}
          {question.allowOther && (
            <p className="ux4g-fs-12 ux4g-text-neutral-tertiary ux4g-fw-medium ux4g-mt-2xs">
              If other, then specify manually
            </p>
          )}

          {/* Continue only for active question */}
          {!readOnly && (
            <div className="ux4g-d-flex ux4g-jc-end ux4g-mt-xs">
              <button
                type="button"
                className="ux4g-btn ux4g-btn-primary ux4g-btn-sm"
                disabled={
                  (!Array.isArray(currentSelection) ||
                    currentSelection.length === 0) &&
                  !otherAnswer.trim()
                }
                onClick={submitMultiChoice}
              >
                Continue
              </button>
            </div>
          )}
        </div>
      );
    }

    return null;
  };

  //    Render previous user answer
  const renderUserAnswer = (question) => {
    const answer = answers[question.id];

    if (!answer) {
      return null;
    }

    let displayAnswer = "";

    if (Array.isArray(answer.label)) {
      displayAnswer = answer.label.join(", ");
    } else {
      displayAnswer = answer.label || answer.value;
    }

    return (
      <div className="ux4g-d-flex ux4g-jc-end ux4g-mt-l">
        <div className="ux4g-d-flex ux4g-inline-gap-xs">
          <div className="ux4g-bg-primary-soft ux4g-radius-m ux4g-px-s ux4g-py-xs">
            <span className="ux4g-fs-12 ux4g-fw-bold ux4g-text-neutral-secondary">{displayAnswer}</span>
          </div>

          <div className="ai-questionnaire-user-avatar">
            <span className="ux4g-fs-12">A</span>
          </div>
        </div>
      </div>
    );
  };

  //    Render AI message
  const renderAIQuestion = (question, index) => {
    const isCurrent = index === currentIndex;

    const hasAnswer = Boolean(answers[question.id]);

    return (
      <div key={question.id} className="ux4g-mb-l">
        <div className="ux4g-d-flex ux4g-ai-start ux4g-inline-gap-s">
          {/* AI ICON */}
          <div className="ai-questionnaire-ai-avatar">
            <img src={ChatIcon} alt="" srcSet="" />
          </div>

          {/* AI MESSAGE */}
          <div className="ux4g-flex-1">
            <div className="ux4g-bg-neutral-soft ux4g-radius-m ux4g-p-s">
              {/* QUESTION HEADER */}
              <div className="ux4g-d-flex ux4g-ai-center ux4g-jc-between ux4g-inline-gap-s">
                <div className="ux4g-fs-12 ux4g-fw-bold">{question.question}</div>

                {question.progress && (
                  <span className="ux4g-fs-11 ux4g-text-neutral-tertiary ux4g-shrink-0">
                    {question.progress.current}/{question.progress.total}
                  </span>
                )}
              </div>

              {/* DESCRIPTION */}
              {question.description && (
                <p className="ux4g-mb-none ux4g-mt-2xs ux4g-fs-12 ux4g-fw-regular ux4g-text-neutral-tertiary">
                  {question.description}
                </p>
              )}

              {/* CONTROLS */}
              {question.type !== "info" && (
                <div className="ux4g-mt-s">
                  {renderQuestionControls(
                    question,
                    answers[question.id],
                    !isCurrent || hasAnswer,
                  )}
                </div>
              )}
            </div>
          </div>
        </div>

        {/* USER ANSWER */}
        {hasAnswer && renderUserAnswer(question)}
      </div>
    );
  };

  return (
    <div className="ux4g-d-flex ux4g-flex-col ai-questionnaire">
      {/* CHAT HISTORY */}
      <div ref={chatBodyRef} className="ai-questionnaire-body ux4g-p-s">
        {questions
          .slice(0, currentIndex + 1)
          .map((question, index) => renderAIQuestion(question, index))}
      </div>

      {/* BOTTOM INPUT */}
      {/* ALWAYS AVAILABLE ANSWER INPUT */}
      {currentQuestion?.type !== "info" && (
        <div className="ux4g-p-s">

          <div className="ai-questionnaire-input">

            <div className="ux4g-input">
            <input
              type="text"
              className="ux4g-input-input ux4g-fs-12"
              placeholder={
                currentQuestion?.placeholder ||
                "Type your answer or pick a suggested option"
              }
              maxLength={currentQuestion?.maxLength}
              value={textAnswer}
              onChange={(event) => {
                setTextAnswer(event.target.value);
              }}
              onKeyDown={(event) => {
                if (event.key === "Enter" && !event.shiftKey) {
                  event.preventDefault();

                  submitTextAnswer();
                }
              }}
              aria-label="Your answer"
            />

            <button
              type="button"
              className="ux4g-btn ux4g-btn-text-primary"
              disabled={!textAnswer.trim()}
              onClick={submitTextAnswer}
              aria-label="Submit answer"
            >
              <span
                className="material-symbols-outlined ux4g-fs-20"
                aria-hidden="true"
              >
                send
              </span>
            </button>
          </div>
          </div>

          {/* {currentQuestion?.maxLength && (
            <div className="ux4g-d-flex ux4g-jc-end ux4g-mt-2xs">
              <span className="ux4g-fs-12 ux4g-text-neutral-tertiary">
                {textAnswer.length}/{currentQuestion.maxLength}
              </span>
            </div>
          )} */}
        </div>
      )}

      {/* COMPLETED STATE */}
      {currentIndex >= questions.length - 1 && answers[currentQuestion?.id] && (
        <div className="ux4g-bt ux4g-pt-s">
          <div className="ux4g-d-flex ux4g-ai-center ux4g-jc-center ux4g-inline-gap-xs">
            <span
              className="material-symbols-outlined ux4g-text-success ux4g-fs-20"
              aria-hidden="true"
            >
              check_circle
            </span>

            <span className="ux4g-fs-12 ux4g-text-success">
              All questions answered
            </span>
          </div>
        </div>
      )}
    </div>
  );
}

export default AIQuestionnaire;

import React from "react";

function Stepper({ steps, currentStep, completedSteps, onStepClick }) {
  return (
    <div className="ux4g-bb ux4g-border-neutral-subtle ux4g-py-m">
      <div className="ux4g-container">
        <ul className="ux4g-stepper ux4g-stepper-horizontal ux4g-stepper-center">
          {steps.map((step, index) => {
            const stepNumber = index + 1;

            // All steps before the current step are considered done
            const isDone = stepNumber < currentStep;

            // Current step
            const isCurrent = stepNumber === currentStep;

            // Only previous and current steps can be clicked
            const isClickable = stepNumber <= currentStep;

            const handleActivate = () => {
              if (isClickable) {
                onStepClick(stepNumber);
              }
            };

            return (
              <li
                key={step}
                className={
                  isDone || isCurrent
                    ? "ux4g-stepper-step ux4g-stepper-done"
                    : // : isDone  ? "ux4g-stepper-step ux4g-stepper-done stepper-is-done"
                      "ux4g-stepper-step ux4g-stepper-completed"
                }
                role="button"
                tabIndex={isClickable ? 0 : -1}
                aria-current={isCurrent ? "step" : undefined}
                aria-disabled={!isClickable}
                onClick={handleActivate}
                onKeyDown={(e) => {
                  if (e.key === "Enter" || e.key === " ") {
                    e.preventDefault();
                    handleActivate();
                  }
                }}
              >
                <div className="ux4g-stepper-head">
                  <span
                    className={
                      isDone || isCurrent
                        ? "ux4g-stepper-head-icon ux4g-stepper-head-icon-active"
                        : "ux4g-stepper-head-icon"
                    }
                  >
                    <span className="ux4g-stepper-head-check ux4g-fs-12">
                      {isDone ? (
                        <span
                          className="material-symbols-outlined"
                          aria-hidden="true"
                        >
                          check
                        </span>
                      ) : (
                        stepNumber
                      )}
                    </span>
                  </span>
                </div>

                <span
                  className={`ux4g-stepper-label ux4g-fs-12 ux4g-fw-medium ${currentStep >= stepNumber ? "ux4g-cursor-pointer ux4g-text-primary" : "ux4g-cursor-not-allowed"}`}
                >
                  {step}
                </span>
              </li>
            );
          })}
        </ul>
      </div>
    </div>
  );
}

export default Stepper;

function StepNavigation({
  currentStep,
  totalSteps,
  saved,
  onPrevious,
  onNext,
  onSave,
}) {
  return (
    <footer className="ux4g-container-fluid ux4g-bt ux4g-border-neutral-subtle ux4g-bottom-0 ux4g-fixed ux4g-bg-neutral">
      <div className="ux4g-container draft-footer ux4g-mx-auto ux4g-d-flex ux4g-ai-center ux4g-jc-end ux4g-inline-gap-xs ux4g-px-xl">
        {/* {currentStep >= 1 && (
            <button
              type="button"
              onClick={onPrevious}
              className="ux4g-btn ux4g-btn-text-neutral ux4g-btn-md"
            >
              Back
            </button>
          )} */}
        <button
          type="button"
          onClick={onSave}
          className="ux4g-btn ux4g-btn-text-neutral ux4g-btn-md"
        >
          <span className="material-symbols-outlined ux4g-fs-18" aria-hidden="true">
            save
          </span>
          {saved ? "Saved" : "Save Draft"}
        </button>
        <button
          type="button"
          onClick={onNext}
          className="ux4g-btn ux4g-btn-primary ux4g-btn-md"
        >
          {currentStep === totalSteps ? "Finalize" : "Save & Continue"}
        </button>
      </div>
    </footer>
  );
}

export default StepNavigation;

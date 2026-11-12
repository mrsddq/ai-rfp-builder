import React from "react";
import { useNavigate } from "react-router-dom";

const NewReview = () => {
    const navigate = useNavigate()
    const handleDraftNavigation = ()=>{
        navigate('/ai-review/new-draft')
    }
    const handleCancel = ()=>{
      navigate('/ai-review')
    }
  return (
    <div className="page-content ux4g-p-l">
      <div className="ux4g-d-flex ux4g-flex-col ux4g-ai-center">
        <div className="ai-review-container">
          <div className="ux4g-border ux4g-radius-m ux4g-p-l ux4g-bg-neutral-elevated">
            <div className="ux4g-mb-m">
              <h3 className="ux4g-fs-16 ux4g-fw-bold ux4g-text-neutral-primary">
                Analysing RFP for medical equipments{" "}
              </h3>
              <div className="ux4g-fs-14 ux4g-text-neutral-secondary">
                RFP · 4.5 MB · 50 Pages · Using RAG over 6 active frameworks
              </div>
            </div>

            <ul className="ux4g-stepper ux4g-stepper-vertical ux4g-stepper-vertical-ld">
              <li className="ux4g-stepper-step ux4g-stepper-done">
                <div className="ux4g-stepper-head">
                  <span className="ux4g-stepper-head-icon ux4g-stepper-head-icon-active">
                    <span className="ux4g-stepper-head-check">1</span>
                  </span>
                </div>
                <div className="ux4g-relative ux4g-vertical-content-group ux4g-text-start">
                  <span className="ux4g-label-l-default ux4g-stepper-label">
                    Parsing Document
                  </span>
                  <span className="ux4g-stepper-description">
                    Extracting content...
                  </span>
                </div>
              </li>
              <li className="ux4g-stepper-step ux4g-stepper-completed">
                <div className="ux4g-stepper-head">
                  <span className="ux4g-stepper-head-icon ux4g-stepper-head-icon-active">
                    <span className="ux4g-stepper-head-check ux4g-stepper-head-check-active">
                      2
                    </span>
                  </span>
                </div>
                <div className="ux4g-relative ux4g-vertical-content-group ux4g-text-start">
                  <span className="ux4g-label-l-default ux4g-stepper-label">
                    Understanding Brief Requirements
                  </span>
                  <span className="ux4g-stepper-description">
                    Analysing document for brief details
                  </span>
                </div>
              </li>
              <li className="ux4g-stepper-step ux4g-stepper-step-pending ux4g-stepper-completed">
                <div className="ux4g-stepper-head">
                  <span className="ux4g-stepper-head-icon">
                    <span className="ux4g-stepper-head-check">3</span>
                  </span>
                </div>
                <div className="ux4g-relative ux4g-vertical-content-group ux4g-text-start">
                  <span className="ux4g-label-l-default ux4g-stepper-label">
                    Retrieving Framework and context
                  </span>
                  <span className="ux4g-stepper-description">
                    Cross referencing knowledge bases
                  </span>
                </div>
              </li>
              <li className="ux4g-stepper-step ux4g-stepper-step-pending ux4g-stepper-completed">
                <div className="ux4g-stepper-head">
                  <span className="ux4g-stepper-head-icon">
                    <span className="ux4g-stepper-head-check">4</span>
                  </span>
                </div>
                <div className="ux4g-relative ux4g-vertical-content-group ux4g-text-start">
                  <span className="ux4g-label-l-default ux4g-stepper-label">
                    Detecting Mandatory Clauses
                  </span>
                  <span className="ux4g-stepper-description">
                    Cross checking against compliance requirements
                  </span>
                </div>
              </li>
              <li className="ux4g-stepper-step ux4g-stepper-step-pending ux4g-stepper-completed">
                <div className="ux4g-stepper-head">
                  <span className="ux4g-stepper-head-icon">
                    <span className="ux4g-stepper-head-check">5</span>
                  </span>
                </div>
                <div className="ux4g-relative ux4g-vertical-content-group ux4g-text-start">
                  <span className="ux4g-label-l-default ux4g-stepper-label">
                    Identifying ambiguities
                  </span>
                  <span className="ux4g-stepper-description">
                    SLA qualifications, Subjective language, Evaluation Gaps
                  </span>
                </div>
              </li>
              <li className="ux4g-stepper-step ux4g-stepper-completed">
                <div className="ux4g-stepper-head">
                  <span className="ux4g-stepper-head-icon ux4g-stepper-warning-icon">
                    <span className="ux4g-stepper-head-check">6</span>
                  </span>
                </div>
                <div className="ux4g-relative ux4g-vertical-content-group ux4g-text-start">
                  <span className="ux4g-label-l-default ux4g-stepper-label">
                    Scoring and Generating Report
                  </span>
                  <span className="ux4g-stepper-description ux4g-stepper-warning">
                    Compliance gaps, Completeness score, and Risk Indicators
                  </span>
                </div>
              </li>
            </ul>
          </div>
          <div className="ux4g-mt-l ux4g-px-m">
          <h5 className="ux4g-fs-14 ux4g-fw-bold ux4g-text-neutral-secondary">
            Your document doesn't fully meet the RFP standards required for a
            thorough AI review. We suggest creating a comprehensive RFP.
          </h5>
          <p className="ux4g-fs-14 ux4g-text-neutral-secondary ux4g-mt-s" >You'll enter a drafting process to create a comprehensive RFP.</p>
          <div className="ux4g-d-flex ux4g-inline-gap-s ux4g-mt-s">
            <button class="ux4g-btn-outline-primary ux4g-btn-sm" onClick={handleCancel}>Cancel Review</button>
            <button class="ux4g-btn-primary ux4g-btn-sm" onClick={handleDraftNavigation}>Draft a RFP</button>
          </div>

          </div>
        </div>
        <div></div>
      </div>
    </div>
  );
};

export default NewReview;

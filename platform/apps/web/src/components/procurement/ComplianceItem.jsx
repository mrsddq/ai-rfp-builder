import React, { useState } from "react";

import CheckIcon from "../../assets/icon/check-icon.svg";

const ComplianceItem = ({ item, serialNumber }) => {
  const [isIgnoring, setIsIgnoring] = useState(false);

  const handleIgnore = () => {
    setIsIgnoring(true);
  };

  const handleReviewAgain = () => {
    setIsIgnoring(false);
  };
  return (
    <div className="ux4g-border ux4g-radius-m ux4g-p-l ux4g-mb-xl ux4g-bg-neutral-elevated">
      <div className="ux4g-d-flex ux4g-flex-col">
        {/* Compliance Header */}
        <div className="ux4g-d-flex">
          {/* Serial Number */}
          <div
            className="ux4g-d-flex ux4g-ai-center ux4g-jc-center ux4g-shrink-0 ux4g-bg-neutral-soft ux4g-text-neutral-secondary ux4g-fs-11 ux4g-fw-medium ux4g-radius-full compliance-sno"
            aria-label={`Compliance item ${serialNumber}`}
          >
            {serialNumber}
          </div>

          {/* Compliance Content */}
          <div className="ux4g-d-flex ux4g-flex-col ux4g-ml-xs ux4g-flex-1">
            <div className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-s ux4g-wrap">
              {/* Severity */}
              <span className="ux4g-tag-tonal-error ux4g-tag-s">
                {item?.status}
              </span>

              {/* Framework */}
              <span className="ux4g-tag-tonal-primary ux4g-tag-s">
                {item?.tag}
              </span>

              {/* Rule */}
              <span className="ux4g-fs-11 ux4g-text-neutral-tertiary ux4g-fw-medium">
                {item?.ref}
              </span>
            </div>

            <p className="ux4g-fs-12 ux4g-fw-medium ux4g-text-neutral-secondary ux4g-mt-xs ux4g-mb-none">
              {item?.desc}
            </p>
          </div>
        </div>

        {/* Recommendation / Ignore State */}
        {isIgnoring ? (
          // Text Field
          <div className="ux4g-my-m">
            <h4 className="ux4g-text-error ux4g-fs-12 ux4g-fw-bold ux4g-mb-xs">
              You ignored a critical recommendation.
            </h4>

            <div className="ux4g-textarea-container ux4g-textarea-sm">
              <div className="ux4g-textarea">
                <textarea
                  className="ux4g-textarea-input ux4g-fw-regular ux4g-fs-12"
                  placeholder="Please explain the reason in detail for record purposes. *"
                  aria-label="Reason for ignoring recommendation"
                ></textarea>
              </div>
              {/* <div className="ux4g-textarea-helper">
              <span className="ux4g-icon-outlined ux4g-textarea-helper-icon">
                error
              </span>
              <span className="ux4g-textarea-helper-text">Error message</span>
            </div> */}
            </div>
          </div>
        ) : (
          //  Recommended Solution
          <div className="ux4g-bg-neutral-soft ux4g-radius-m ux4g-px-l ux4g-py-xs ux4g-my-m">
            <div className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-xs">
              <img src={CheckIcon} alt="" aria-hidden="true" />

              <h4 className="ux4g-fs-12 ux4g-fw-bold ux4g-text-neutral-primary ux4g-mb-none">
                Recommended Solution
              </h4>
            </div>

            <p className="ux4g-text-neutral-secondary ux4g-fs-11 ux4g-fw-medium ux4g-mt-2xs ux4g-mb-none">
              {item?.recommend}
            </p>
          </div>
        )}

        {/* Actions */}
        <div className="ux4g-d-flex ux4g-inline-gap-xs ux4g-wrap">
          <button
            type="button"
            className="ux4g-btn ux4g-btn-outline-primary ux4g-btn-sm"
          >
            Accept Recommendation
          </button>
          {isIgnoring ? (
            <button
              type="button"
              className="ux4g-btn ux4g-btn-outline-neutral ux4g-btn-xs"
              onClick={handleReviewAgain}
            >
              Review Recommendation Again
            </button>
          ) : (
            <button
              type="button"
              className="ux4g-btn ux4g-btn-outline-neutral ux4g-btn-xs"
              onClick={handleIgnore}
            >
              Ignore
            </button>
          )}
        </div>
      </div>
    </div>
  );
};

export default ComplianceItem;

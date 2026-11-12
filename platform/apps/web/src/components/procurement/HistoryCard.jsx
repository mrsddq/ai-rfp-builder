import React from "react";

const HistoryCard = () => {
  return (
    <div className="ux4g-my-xl">
      <div className="ux4g-border ux4g-py-m ux4g-radius-m ux4g-bg-neutral-elevated">
        <h5 className="ux4g-fs-14 ux4g-text-neutral-secondary ux4g-fw-bold ux4g-d-flex ux4g-ai-center ux4g-inline-gap-xs ux4g-bb ux4g-px-l ux4g-pb-s">
          <span className="material-symbols-outlined ux4g-fs-16" aria-hidden="true">
            description
          </span>
          Update History
        </h5>
        <div className="ux4g-d-flex ux4g-flex-col ux4g-px-l">
          <div className="ux4g-pt-s">
            <div className="ux4g-label-s-default ux4g-text-neutral-tertiary">
              Created On
            </div>
            <div className="ux4g-body-xs-default ux4g-fw-medium ux4g-text-neutral-secondary">
              24 Jul 2026, 17:30
            </div>
          </div>
          <div className="ux4g-pt-xs">
            <div className="ux4g-label-s-default ux4g-text-neutral-tertiary">
              Last Updated
            </div>
            <div className="ux4g-body-xs-default ux4g-fw-medium ux4g-text-neutral-secondary">
              NA
            </div>
          </div>
          <div className="ux4g-pt-xs">
            <div className="ux4g-label-s-default ux4g-text-neutral-tertiary">
              Drafted by
            </div>
            <div className="ux4g-body-xs-default ux4g-fw-medium ux4g-text-neutral-secondary">
              Avinash Singh
            </div>
          </div>

          <div className="ux4g-pt-s ux4g-mt-xs">
            <a className="ux4g-text-link-sm ux4g-fs-12" href="#" target="_blank" rel="noopener noreferrer">View Update Log</a>
          </div>
        </div>
      </div>
    </div>
  );
};

export default HistoryCard;

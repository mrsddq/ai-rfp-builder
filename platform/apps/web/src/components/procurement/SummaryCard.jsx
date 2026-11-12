import React from "react";

const SummaryCard = () => {
  return (
    <div className="ux4g-my-xl">
      <div className="ux4g-border ux4g-py-s ux4g-radius-m ux4g-bg-neutral-elevated">
        <h5 className="ux4g-fs-14 ux4g-text-neutral-secondary ux4g-fw-bold ux4g-d-flex ux4g-ai-center ux4g-inline-gap-xs ux4g-bb ux4g-px-l ux4g-pb-s">
          <span className="material-symbols-outlined ux4g-fs-16" aria-hidden="true">
            description
          </span>
          Summary Requirement
        </h5>
        <div className="ux4g-d-flex ux4g-flex-col ux4g-px-l">
          <div className="ux4g-pt-s">
            <div className="ux4g-label-m-default ux4g-text-neutral-tertiary">
              Procurement Title
            </div>
            <div className="ux4g-body-xs-default ux4g-fw-medium ux4g-text-neutral-secondary">
              Supply of Medical Equipment to District Hospitals Phase III
            </div>
          </div>
          <div className="ux4g-pt-s">
            <div className="ux4g-label-m-default ux4g-text-neutral-tertiary">
              Ministry
            </div>
            <div className="ux4g-body-xs-default ux4g-fw-medium ux4g-text-neutral-secondary">
              Ministry of Health & Family Welfare
            </div>
          </div>
          <div className="ux4g-pt-s">
            <div className="ux4g-label-m-default ux4g-text-neutral-tertiary">
              Document Type
            </div>
            <div className="ux4g-body-xs-default ux4g-fw-medium ux4g-text-neutral-secondary">
              Request for Proposal (RFP)
            </div>
          </div>
          <div className="ux4g-pt-s">
            <div className="ux4g-label-m-default ux4g-text-neutral-tertiary">
              Category
            </div>
            <div className="ux4g-body-xs-default ux4g-fw-medium ux4g-text-neutral-secondary">
              Healthcare
            </div>
          </div>
          <div className="ux4g-pt-s">
            <div className="ux4g-label-m-default ux4g-text-neutral-tertiary">
              Ext. Value
            </div>
            <div className="ux4g-body-xs-default ux4g-fw-medium ux4g-text-neutral-secondary">
              ₹ 87.50 Cr
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};

export default SummaryCard;

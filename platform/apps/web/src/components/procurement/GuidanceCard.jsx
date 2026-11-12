import React from "react";

const GuidanceCard = ({ list }) => {
  return (
    <div className="ux4g-border ux4g-py-m ux4g-px-l ux4g-radius-m ux4g-bg-neutral-elevated">
      <div className="ux4g-d-flex ux4g-flex-col">
        <h5 className="ux4g-mb-xs ux4g-d-flex ux4g-ai-center ux4g-inline-gap-xs ux4g-fs-14 ux4g-fw-bold ux4g-text-neutral-secondary">
          <span className="material-symbols-outlined ux4g-fs-14 ux4g-me-md">
            auto_awesome
          </span>
          Guidance
        </h5>
        <div className="ux4g-relative">
          <ul className="ux4g-list-disc ux4g-text-neutral-secondary ux4g-fs-12 ux4g-fw-regular">
            {list?.map((elem, index) => (
              <li key={index}>{elem}</li>
            ))}
          </ul>
        </div>
      </div>
    </div>
  );
};

export default GuidanceCard;

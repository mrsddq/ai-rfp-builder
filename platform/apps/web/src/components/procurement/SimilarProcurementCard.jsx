import React, { useState } from "react";



const SimilarProcurementCard = ({procurement}) => {
  const [isOpen, setIsOpen] = useState(false);
  return (
    <div className="ux4g-mb-l">
      <div className="ux4g-border ux4g-py-m ux4g-radius-l ux4g-bg-neutral-elevated">
        <div className="ux4g-d-flex ux4g-flex-col ux4g-px-l">
            {/* Title  */}
          <div className="">
            <div className="ux4g-fs-12 ux4g-text-neutral-secondary ux4g-fw-bold">
              {procurement.title}
            </div>
            <div className="ux4g-fs-11 ux4g-text-neutral-secondary ux4g-mt-2xs ux4g-fw-medium">
              {procurement.sub}
            </div>
          </div>
          {/* Desc  */}
          <div className="ux4g-fs-11 ux4g-fw-medium ux4g-text-neutral-tertiary ux4g-mt-s ux4g-bb ux4g-pb-xs ux4g-border-neutral-subtle">
            {procurement.desc}
          </div>
          {/* Accordion  */}
          <div className="ux4g-mt-2xs">
            {/* Accordion Header */}
            <button
              type="button"
              className="key-reference-header ux4g-w-100 ux4g-d-flex"
              onClick={() => setIsOpen((previous) => !previous)}
              aria-expanded={isOpen}
              aria-controls={`key-reference-points-${procurement.id}`}
            >
              <span className="ux4g-fs-11 ux4g-fw-medium ux4g-text-neutral-tertiary">
                Key Reference Points
              </span>

              <span
                className={`material-symbols-outlined ux4g-fs-16 ux4g-ml-xs ${
                  isOpen ? "key-reference-icon-open" : ""
                }`}
                aria-hidden="true"
              >
                keyboard_arrow_down
              </span>
            </button>

            {/* Accordion Content */}
            <div
              id={`key-reference-points-${procurement.id}`}
              className={`key-reference-content ${
                isOpen ? "key-reference-content-open" : ""
              }`}
            >
              <div className="ux4g-pt-2xs">
                <ul className="ux4g-mb-none ux4g-fs-11 ux4g-fw-medium ux4g-text-neutral-tertiary">
                  {procurement.points?.map((point) => (
                    <li
                      key={point.id}
                      className="ux4g-mb-2xs"
                    >
                      {point.name}
                    </li>
                  ))}
                </ul>
              </div>
            </div>
          </div>

          <div className="ux4g-fs-11 ux4g-fw-medium ux4g-text-neutral-tertiary ux4g-mt-2xs">
            Corrigenda - {procurement.date}
          </div>
          <div className="ux4g-fs-11 ux4g-fw-medium ux4g-text-neutral-tertiary ux4g-mt-s ux4g-d-flex ux4g-jc-between ux4g-wrap ux4g-ai-center">
            <span>{procurement.fileNo}</span>
            <span>{procurement.est} · {procurement.year}</span>
          </div>
          <div className="ux4g-fs-11 ux4g-fw-medium ux4g-text-neutral-tertiary ux4g-mt-s ux4g-bt ux4g-pt-xs ux4g-d-flex ux4g-jc-between ux4g-wrap ux4g-ai-center">
            <span className="ux4g-d-flex ux4g-ai-center">
              Relevance{" "}
              <span className="ux4g-badge-digit-success ux4g-fs-11 ux4g-ml-2xs">
                {procurement.relevance}%
              </span>
            </span>
            <label className="ux4g-switch ux4g-switch-sm">
              <input
                defaultChecked
                className="ux4g-switch-input"
                type="checkbox"
                aria-label={`Use ${procurement.title} as reference`}
              />
              <div className="ux4g-switch-control">
                <span className="ux4g-switch-track">
                  <span className="ux4g-switch-thumb"></span>
                </span>
              </div>
            </label>
          </div>
        </div>
      </div>
    </div>
  );
};

export default SimilarProcurementCard;

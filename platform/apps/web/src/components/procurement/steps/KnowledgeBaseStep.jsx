import React, { useState } from "react";
import Title from "../Title";
import GuidanceCard from "../GuidanceCard";
import SummaryCard from "../SummaryCard";
const knowledgeBase = [
  {
    id: 1,
    name: "Manual on Policies & Procedures for Purchase of Goods (MoPP)",
    tag: "Union/Central",
  },
  {
    id: 2,
    name: "Manual on Policies & Procedures for Purchase of Goods (MoPP)",
    tag: "Union/Central",
  },
  {
    id: 3,
    name: "Manual on Policies & Procedures for Purchase of Goods (MoPP)",
    tag: "State",
  },
  {
    id: 4,
    name: "Manual on Policies & Procedures for Purchase of Goods (MoPP)",
    tag: "State",
  },
  {
    id: 5,
    name: "Manual on Policies & Procedures for Purchase of Goods (MoPP)",
    tag: "State",
  },
];

const KnowledgeBaseStep = ({ data, updateForm, errors }) => {
  const [selectedTemplateIds, setSelectedTemplateIds] = useState([]);
  const handleTemplateChange = (templateId) => {
    setSelectedTemplateIds((prev) => {
      if (prev.includes(templateId)) {
        return prev.filter((id) => id !== templateId);
      }

      return [...prev, templateId];
    });
  };
  return (
    <div className="stepper-content ux4g-row">
      <section className="ux4g-col-8">
        <div className="ux4g-px-l">
          <Title
            heading="Step 3: Knowledge Base"
            subHeading="3 of 8 steps complete . 2 steps done"
          />
          {/* Main Content */}
          {/* Search Input  */}
          <div className="ux4g-search-container ux4g-search-m ux4g-mb-s">
            <div className="ux4g-search">
              <input
                aria-label="Search knowledge base documents by name, authority, or tag…"
                className="ux4g-search-input ux4g-fs-14 ux4g-fw-regular"
                placeholder="Search knowledge base documents by name, authority, or tag…"
                type="text"
              />
              <div className="ux4g-search-actions">
                <button
                  aria-label="Clear search"
                  className="ux4g-search-action-btn ux4g-search-clear"
                  type="button"
                >
                  <span className="ux4g-icon-outlined">close</span>
                </button>
              </div>
              <button className="ux4g-search-btn" type="submit">
                <span className="ux4g-icon-outlined">search</span>
              </button>
            </div>
          </div>

          {/* Clear All Card  */}
          <div
            className="ux4g-border ux4g-border-success ux4g-radius-m
           ux4g-bg-success-soft ux4g-mb-l"
          >
            <div className="ux4g-card-body ux4g-d-flex ux4g-flex-col">
              <div className="card-group ux4g-d-flex ux4g-ai-center ux4g-jc-between">
                <p className="ux4g-fs-12 ux4g-fw-medium ux4g-text-neutral-secondary ">
                  {selectedTemplateIds?.length} knowledge bases selected · These
                  will be used to guide your draft generation
                </p>
                <span
                  className="ux4g-fs-12 ux4g-fw-medium ux4g-cursor-pointer ux4g-text-neutral-primary"
                  onClick={() => setSelectedTemplateIds([])}
                >
                  Clear all
                </span>
              </div>
            </div>
          </div>

          <div className="ux4g-d-flex ux4g-ai-center ux4g-jc-between">
            <div className="ux4g-mb-s">
              <h1 className="ux4g-fs-14 ux4g-fw-bold ux4g-text-neutral-secondary">
                Recommended Knowledge Bases
              </h1>
              <p className="ux4g-fs-12 ux4g-fw-regular ux4g-text-neutral-tertiary">
                Matched to your RFP document type and Healthcare procurement
                category
              </p>
            </div>
            <span className="ux4g-border-bold ux4g-px-s ux4g-fs-12 ux4g-radius-full ux4g-text-neutral-primary ux4g-fw-medium">
              {selectedTemplateIds?.length}/4 Selected
            </span>
          </div>
          {/* Knowledge Base List */}
          <div className="template ux4g-d-flex ux4g-flex-col ux4g-stack-gap-s ux4g-mt-2xs ux4g-mb-2xl">
            {knowledgeBase.map((template) => {
              const isChecked = selectedTemplateIds.includes(template.id);

              return (
                <div
                  key={template.id}
                  className={`ux4g-d-flex ux4g-ai-center ux4g-jc-between ux4g-border ux4g-radius-s ux4g-px-l ux4g-py-l ${
                    isChecked
                      ? "ux4g-border-primary-strong ux4g-bg-primary"
                      : "ux4g-bg-neutral-elevated"
                  }`}
                >
                  <div className="template-content">
                    <label className="ux4g-checkbox ux4g-checkbox-sm">
                      <input
                        type="checkbox"
                        className="ux4g-checkbox-input "
                        checked={isChecked}
                        onChange={() => handleTemplateChange(template.id)}
                      />

                      <div className="ux4g-checkbox-control">
                        <span className="ux4g-checkmark"></span>
                      </div>

                      <div className="ux4g-checkbox-content ux4g-ml-2xs">
                        <div className="ux4g-checkbox-header">
                          <span
                            className={`ux4g-checkbox-label ux4g-fw-bold ux4g-fs-12 ${
                              isChecked ? "ux4g-text-primary " : ""
                            }`}
                          >
                            {template.name}
                          </span>
                        </div>
                        <span className="ux4g-border ux4g-px-xs ux4g-py-2xs ux4g-fs-11 ux4g-fw-medium ux4g-radius-m ux4g-bg-info-soft ux4g-border-info ux4g-text-info">
                          {template?.tag}
                        </span>
                      </div>
                    </label>
                  </div>

                  <a
                    className="ux4g-text-link-sm ux4g-fs-12 ux4g-text-no-underline"
                    href="#"
                  >
                    View in Detail
                    <span className="material-symbols-outlined ux4g-fs-14 ux4g-text-primary">
                      arrow_outward
                    </span>
                  </a>
                </div>
              );
            })}
          </div>
        </div>
      </section>

      {/* Guidance */}
      <aside className="ux4g-col-4 ">
        <GuidanceCard
          list={[
            "Always include GFR 2017 as base",
            "Add CVC for tenders > ₹10 Cr",
            "Sectoral frameworks improve relevance",
          ]}
        />
        <SummaryCard />
      </aside>
    </div>
  );
};

export default KnowledgeBaseStep;

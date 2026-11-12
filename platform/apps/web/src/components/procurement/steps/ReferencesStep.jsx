import React, { useState } from "react";
import Title from "../Title";
import SimilarProcurementCard from "../SimilarProcurementCard";
const referenceData = [
  {
    id: 1,
    name: "Turnkey Supply, Installation & Commissioning — Clause 3.1–3.8",
    desc: "Comprehensive SoW covering supply, delivery, installation, acceptance testing, training, and defect liability period for multi-site hospital equipment.",
    tag: "Scope of Work",
    from: "TND-2024-0731",
  },
  {
    id: 2,
    name: "Turnkey Supply, Installation & Commissioning — Clause 3.1–3.8",
    desc: "Comprehensive SoW covering supply, delivery, installation, acceptance testing, training, and defect liability period for multi-site hospital equipment.",
    tag: "Eligibility",
    match: "High",
    from: "TND-2024-0731",
  },
  {
    id: 3,
    name: "Turnkey Supply, Installation & Commissioning — Clause 3.1–3.8",
    desc: "Comprehensive SoW covering supply, delivery, installation, acceptance testing, training, and defect liability period for multi-site hospital equipment.",
    tag: "Evaluation",
    match: "Medium",
    from: "TND-2024-0731",
  },
  {
    id: 4,
    name: "Turnkey Supply, Installation & Commissioning — Clause 3.1–3.8",
    desc: "Comprehensive SoW covering supply, delivery, installation, acceptance testing, training, and defect liability period for multi-site hospital equipment.",
    tag: "Scope of Work",
    match: "Low",
    from: "TND-2024-0731",
  },
  {
    id: 5,
    name: "Turnkey Supply, Installation & Commissioning — Clause 3.1–3.8",
    desc: "Comprehensive SoW covering supply, delivery, installation, acceptance testing, training, and defect liability period for multi-site hospital equipment.",
    tag: "Scope of Work",
    from: "TND-2024-0731",
  },
];
const data = [
  {
    id: 1,
    title: "Supply of Medical Equipment — NHM Phase II",
    sub: "Ministry of Health & Family Welfare",
    desc: "Identical category (healthcare equipment), same procurement type (RFP), comparable value band, same ministry. Eligibility and evaluation structure closely mirrors your current requirement.",
    points: [
      {
        id: 1,
        name: "Scope : Turnkey supply, installation & commissioning across 52 hospitals",
      },
      {
        id: 2,
        name: "Eligibility : 5 yrs experience, ₹150 Cr turnover, 2 similar projects",
      },
      {
        id: 3,
        name: "Evaluation : QCBS 70:30 — technical score includes site visit",
      },
      {
        id: 4,
        name: "Commercial : EMD ₹50L, 3-year warranty, 5-year AMC post warranty",
      },
    ],
    date: "2 Jul 2026",
    fileNo: "TND-2024-0731",
    est: "₹ 94.2 Cr",
    year: 2024,
    relevance: 95,
  },
  {
    id: 2,
    title: "District Hospital Equipment Procurement — Karnataka",
    sub: "Dept. of Health & Family Welfare, Karnataka",
    desc: "Strong match on equipment categories (OT, ICU, Lab). Phased delivery sched...",
    points: [
      {
        id: 1,
        name: "Scope : Turnkey supply, installation & commissioning across 52 hospitals",
      },
      {
        id: 2,
        name: "Eligibility : 5 yrs experience, ₹150 Cr turnover, 2 similar projects",
      },
      {
        id: 3,
        name: "Evaluation : QCBS 70:30 — technical score includes site visit",
      },
      {
        id: 4,
        name: "Commercial : EMD ₹50L, 3-year warranty, 5-year AMC post warranty",
      },
    ],
    date: "2 Aug 2024",
    fileNo: "TND-2023-0615",
    est: "₹ 61.8 Cr",
    year: 2023,
    relevance: 90,
  },

];

const ReferencesStep = () => {
  const [selectedTemplateIds, setSelectedTemplateIds] = useState([1, 2, 3, 4]);
  const handleTemplateChange = (templateId) => {
    setSelectedTemplateIds((prev) => {
      if (prev.includes(templateId)) {
        return prev.filter((id) => id !== templateId);
      }

      return [...prev, templateId];
    });
  };
  return (
    <>
      <div className="stepper-content ux4g-row">
        <section className="ux4g-col-8">
          <div className="ux4g-px-l">
            <Title
              heading="Step 5: References"
              subHeading="5 of 8 steps complete · 4 steps done"
            />
            {/* Main Content */}
            <div className="ux4g-d-flex ux4g-ai-center ux4g-jc-between">
              <div className="ux4g-mb-2xs">
                <h2 className="ux4g-fs-14 ux4g-fw-bold ux4g-text-neutral-primary">
                  Top Matching Reference Clauses
                </h2>
                <p className="ux4g-fs-12 ux4g-fw-regular ux4g-text-neutral-tertiary">
                  Extracted from 4 similar past procurements · Select to include
                  in your tender
                </p>
              </div>
              <span className="ux4g-border-bold ux4g-border-neutral-strong ux4g-px-s ux4g-fs-11 ux4g-radius-full ux4g-text-neutral-primary ux4g-fw-medium">
                {selectedTemplateIds?.length}/4 Selected
              </span>
            </div>
            {/* References List */}
            <div className="template ux4g-d-flex ux4g-flex-col ux4g-stack-gap-s ux4g-mt-s ux4g-mb-2xl">
              {referenceData.map((template) => {
                const isChecked = selectedTemplateIds.includes(template.id);

                return (
                  <div
                    key={template.id}
                    className={`ux4g-d-flex ux4g-ai-center ux4g-jc-between ux4g-border ux4g-radius-m ux4g-px-l ux4g-py-l ${
                      isChecked
                        ? "ux4g-border-primary-strong ux4g-bg-primary"
                        : "ux4g-bg-neutral-elevated"
                    }`}
                  >
                    <div className="template-content">
                      <label className="ux4g-checkbox ux4g-checkbox-sm">
                        <input
                          type="checkbox"
                          className="ux4g-checkbox-input"
                          checked={isChecked}
                          onChange={() => handleTemplateChange(template.id)}
                        />

                        <div className="ux4g-checkbox-control">
                          <span className="ux4g-checkmark"></span>
                        </div>

                        <div className="ux4g-checkbox-content ux4g-ml-2xs">
                          <span
                            className={`ux4g-checkbox-label ux4g-fs-12 ux4g-fw-bold ${
                              isChecked ? "ux4g-text-primary " : ""
                            }`}
                          >
                            {template.name}
                          </span>
                        </div>
                      </label>
                      <div className="ux4g-ml-xl ux4g-fs-12 ux4g-text-neutral-secondary ux4g-fw-regular ux4g-mt-2xs">
                        <p>{template?.desc}</p>
                        <div className="ux4g-d-flex ux4g-flex-row ux4g-ai-center ux4g-wrap ux4g-inline-gap-s ux4g-mt-xs">
                          {template?.tag && (
                            <span className="ux4g-border ux4g-px-xs ux4g-py-2xs ux4g-fs-11 ux4g-fw-medium ux4g-radius-m ux4g-bg-info-soft ux4g-border-info ux4g-text-info">
                              {template?.tag}
                            </span>
                          )}
                          {template?.match && (
                            <span className="ux4g-border ux4g-px-xs ux4g-py-2xs ux4g-fs-11 ux4g-fw-medium ux4g-radius-m ux4g-bg-primary-soft ux4g-text-primary">
                              {template?.match}
                            </span>
                          )}
                          <span className="ux4g-text-neutral-tertiary ux4g-fw-medium ux4g-fs-11">
                            from {template?.from}
                          </span>
                        </div>
                      </div>
                    </div>
                  </div>
                );
              })}
            </div>
          </div>
        </section>

        {/* Guidance */}
        <aside className="ux4g-col-4 ">
          <Title
            heading="Similar Past Procurements"
            subHeading="Hover to highlight matching clauses"
          />
          {data.map((procurement) => (
            <SimilarProcurementCard
              key={procurement.id}
              procurement={procurement}
            />
          ))}
        </aside>
      </div>
    </>
  );
};

export default ReferencesStep;

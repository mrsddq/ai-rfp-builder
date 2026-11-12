import React, { useState } from "react";
import AiIcon from "../../../assets/icon/ai-icon.svg";
import SelectField from "../../common/SelectField";
import Title from "../Title";
import GuidanceCard from "../GuidanceCard";
import SummaryCard from "../SummaryCard";

const templates = [
  {
    id: 1,
    name: "Standard RFP for Medical Equipment Procurement",
  },
  {
    id: 2,
    name: "World Bank Standard Bidding Document — Goods",
  },
  {
    id: 3,
    name: "GeM Standard Bid Document — Healthcare Supplies v3.1",
  },
  {
    id: 4,
    name: "CPWD Standard Bidding Document (Goods & Plant)",
  },
  {
    id: 5,
    name: "NIC Standard RFP — IT-Enabled Health Systems",
  },
];
const eMethods = [
  {
    id: 1,
    name: "QCBS 70:30",
  },
  {
    id: 2,
    name: "QCBS 70:30",
  },
  {
    id: 3,
    name: "QCBS 70:30",
  },
  {
    id: 4,
    name: "QCBS 70:30",
  },
  {
    id: 5,
    name: "QCBS 70:30",
  },
];

const DocumentTemplateStep = ({ data, updateForm, errors }) => {
  const [selectedTemplateIds, setSelectedTemplateIds] = useState([]);
  const [selectedEMethod, setSelectedEMethod] = useState(null);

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
            heading="Step 2: Document & Template"
            subHeading="2 of 8 steps complete . 1 step done"
          />

          {/* Main Content */}
          <div className="ux4g-mb-l">
            <div className="ux4g-card ux4g-border ux4g-border-success ux4g-radius-m ux4g-bg-success-soft">
              <div className="ux4g-card-body">
                <h5 className="ux4g-mb-2xs ux4g-d-flex ux4g-ai-center ux4g-inline-gap-xs ux4g-text-success ux4g-fw-bold ux4g-fs-12">
                  <img src={AiIcon} alt="" className="ux4g-mr-xs" />
                  AI Recommended
                </h5>

                <p className="ux4g-pl-xl ux4g-mb-none ux4g-fs-12 ux4g-fw-regular ux4g-text-neutral-primary">
                  Based on your procurement category, value, and 14 similar past
                  requests, we recommend an RFP document type.
                </p>
              </div>
            </div>
          </div>

          {/* Document Title */}
          <div className="ux4g-mb-l">
            <div className="ux4g-row">
              <div className="ux4g-col-12 ux4g-mb-m">
                <SelectField
                  label="Document Type"
                  inputId="d-type"
                  required
                  value={data.documentType}
                  hint="You can override the recommendation if needed."
                  onChange={(value) =>
                    updateForm({
                      documentType: value,
                    })
                  }
                  placeholder="Select Type.."
                  options={[
                    "Request For Proposal (RFP)",
                    "Request For Quotation (RFQ)",
                    "Request for Empanelment (RFE)",
                    "Expression of Interest (EOI)",
                  ]}
                  error={errors.documentType}
                />
              </div>
              <div className="ux4g-col-12">
                <label className="ux4g-fs-14 ux4g-fw-medium ux4g-text-neutral-primary">
                  Evaluation Method
                  <span className="ux4g-text-error-default ux4g-ml-2xs">*</span>
                </label>
                <div className="ux4g-d-flex ux4g-flex-row ux4g-mt-2xs ux4g-wrap ux4g-inline-gap-s">
                  {eMethods?.map((item) => {
                    const isSelected = selectedEMethod === item?.id;

                    return (
                      <button
                        type="button"
                        key={item?.id}
                        aria-pressed={isSelected}
                        className={`ux4g-btn ux4g-btn-sm ux4g-fw-medium ${
                          isSelected
                            ? "ux4g-btn-tonal-primary"
                            : "ux4g-btn-outline-neutral"
                        }`}
                        onClick={() => setSelectedEMethod(item?.id)}
                      >
                        {item?.name}
                      </button>
                    );
                  })}
                </div>
              </div>
            </div>
          </div>

          {/* Template Section  */}
          <div className="ux4g-d-flex ux4g-jc-between ux4g-ai-center">
            <div className="ux4g-fs-14 ux4g-fw-medium ux4g-text-neutral-primary">
              Select Template
              <span className="ux4g-text-error-default">*</span>{" "}
            </div>
            <div className="ux4g-fs-12 ux4g-fw-medium ux4g-text-neutral-tertiary">
              {templates.length} template{templates.length !== 1 ? "s" : ""}{" "}
              available
            </div>
            <div>
              <button
                type="button"
                className="ux4g-btn ux4g-btn-sm ux4g-btn-outline-neutral ux4g-fw-medium"
              >
                <span
                  className="material-symbols-outlined ux4g-fs-20"
                  aria-hidden="true"
                >
                  attachment
                </span>
                Upload Template
              </button>
            </div>
          </div>
          {/* Template List */}
          <div className="template ux4g-d-flex ux4g-flex-col ux4g-stack-gap-s ux4g-mt-s ux4g-mb-2xl">
            {templates.map((template) => {
              const isChecked = selectedTemplateIds.includes(template.id);

              return (
                <div
                  key={template.id}
                  className={`ux4g-d-flex ux4g-ai-center ux4g-jc-between ux4g-border ux4g-radius-s ux4g-px-l ux4g-py-s ${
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
                        <div className="ux4g-checkbox-header">
                          <span
                            className={`ux4g-checkbox-label ux4g-fw-bold ux4g-fs-12 ${
                              isChecked ? "ux4g-text-primary" : ""
                            }`}
                          >
                            {template.name}
                          </span>
                        </div>
                      </div>
                    </label>
                  </div>

                  <button
                    type="button"
                    className="ux4g-btn ux4g-btn-sm ux4g-btn-text-primary ux4g-fw-medium"
                    // onClick={() => handleViewTemplate(template.id)}
                  >
                    View
                  </button>
                </div>
              );
            })}
          </div>
        </div>
      </section>

      {/* Guidance */}
      <aside className="ux4g-col-4">
        <GuidanceCard
          list={[
            "QCBS suits consulting/design heavy work",
            "L1 (lowest-bid) works for standardised goods",
            "Two-bid process recommended above ₹10 Cr",
          ]}
        />
        <SummaryCard />
      </aside>
    </div>
  );
};

export default DocumentTemplateStep;

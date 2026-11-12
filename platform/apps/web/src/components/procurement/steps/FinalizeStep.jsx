import React from "react";
import GuidanceCard from "../GuidanceCard";
import HistoryCard from "../HistoryCard";

const FinalizeStep = () => {
  return (
    <>
      <div className="stepper-content ux4g-row">
        <section className="ux4g-col-8">
          <div className="ux4g-px-l">
            {/* Main Content */}
            <div className="ux4g-bg-success ux4g-border ux4g-radius-m ux4g-border-success-strong ux4g-px-2xl ux4g-py-2xl">
              <div className="ux4g-text-center ux4g-px-2xl ux4g-d-flex ux4g-flex-col ux4g-ai-center">
                <div className="final-check ux4g-bg-success-strong ux4g-radius-full ux4g-d-flex ux4g-ai-center ux4g-jc-center">
                  <span className="material-symbols-outlined ux4g-fs-32">
                    check
                  </span>
                </div>
                <h2 className="ux4g-text-neutral-secondary ux4g-fw-bold ux4g-fs-16 ux4g-mt-m">
                  Tender Document Ready
                </h2>
                <p className="ux4g-text-neutral-secondary ux4g-fw-regular ux4g-fs-14 ux4g-mt-2xs">
                  Your RFP for{" "}
                  <span className="ux4g-text-success ux4g-fw-semibold">
                    Supply of Medical Equipment to District Hospitals
                  </span>{" "}
                  has been compiled, reviewed, and is ready for download or
                  submission.
                </p>
                <div className="ux4g-d-flex ux4g-inline-gap-xs ux4g-jc-center ux4g-ai-center ux4g-mt-m">
                  <span className="ux4g-tag-tonal-primary">RFP</span>
                  <span className="ux4g-tag-tonal-neutral">
                    All steps completed
                  </span>
                  <span className="ux4g-tag-tonal-success">
                    Compliance Reviewed
                  </span>
                </div>
              </div>
            </div>

            <div className="ux4g-mt-l">
              <h2 className="ux4g-fs-14 ux4g-fw-bold ux4g-mb-xs ux4g-text-neutral-primary">
                Download
              </h2>
              <div className="ux4g-row ux4g-gutter-l">
                {/* PDF Download */}
                <div className="ux4g-col-6">
                  <div className="ux4g-border ux4g-radius-m ux4g-px-m ux4g-py-s ux4g-bg-neutral-elevated ux4g-h-100">
                    <div className="ux4g-d-flex ux4g-jc-between ux4g-ai-center ux4g-h-100">
                      {/* File Information */}
                      <div className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-l">
                        <div className="finalize-file-icon ux4g-bg-primary ux4g-radius-m ux4g-d-flex ux4g-jc-center ux4g-ai-center">
                          <span
                            className="material-symbols-outlined ux4g-fs-18 ux4g-text-primary"
                            aria-hidden="true"
                          >
                            picture_as_pdf
                          </span>
                        </div>

                        <div>
                          <div className="ux4g-fw-bold ux4g-fs-12 ux4g-text-neutral-secondary">
                            Download PDF
                          </div>

                          <div className="ux4g-fw-medium ux4g-fs-12 ux4g-text-neutral-tertiary">
                            Formatted for print & portal upload
                          </div>
                        </div>
                      </div>

                      {/* Download Action */}
                      <button
                        type="button"
                        className="ux4g-btn-text-primary ux4g-d-flex ux4g-ai-center ux4g-jc-center"
                        aria-label="Download PDF"
                      >
                        <span
                          className="material-symbols-outlined ux4g-fs-20 ux4g-text-neutral-tertiary"
                          aria-hidden="true"
                        >
                          file_download
                        </span>
                      </button>
                    </div>
                  </div>
                </div>

                {/* Download DOCX */}
                <div className="ux4g-col-6">
                  <div className="ux4g-border ux4g-radius-m ux4g-px-m ux4g-py-s ux4g-bg-neutral-elevated ux4g-h-100">
                    <div className="ux4g-d-flex ux4g-jc-between ux4g-ai-center ux4g-h-100">
                      {/* File Information */}
                      <div className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-l">
                        <div className="finalize-file-icon ux4g-bg-primary ux4g-radius-m ux4g-d-flex ux4g-jc-center ux4g-ai-center">
                          <span
                            className="material-symbols-outlined ux4g-fs-18 ux4g-text-primary"
                            aria-hidden="true"
                          >
                            sticky_note
                          </span>
                        </div>

                        <div>
                          <div className="ux4g-fw-bold ux4g-fs-12 ux4g-text-neutral-secondary">
                            Download DOCX
                          </div>

                          <div className="ux4g-fw-medium ux4g-fs-12 ux4g-text-neutral-tertiary">
                            Editable Word document
                          </div>
                        </div>
                      </div>

                      {/* Download Action */}
                      <button
                        type="button"
                        className="ux4g-btn-text-primary ux4g-d-flex ux4g-ai-center ux4g-jc-center"
                        aria-label="Download DOCX"
                      >
                        <span
                          className="material-symbols-outlined ux4g-fs-20 ux4g-text-neutral-tertiary"
                          aria-hidden="true"
                        >
                          file_download
                        </span>
                      </button>
                    </div>
                  </div>
                </div>
              </div>
            </div>

            <div className="ux4g-my-l">
              <h2 className="ux4g-fs-14 ux4g-fw-bold ux4g-mb-xs ux4g-text-neutral-primary">
                RFP Summary
              </h2>
              <div className="ux4g-border ux4g-radius-m ux4g-bg-neutral-elevated">
                <div className="ux4g-bb ux4g-border-neutral-subtle ">
                  <div className="ux4g-d-flex ux4g-jc-between ux4g-px-m ux4g-py-m ">
                    <div className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-xs">
                      <span
                        className="material-symbols-outlined ux4g-fs-16 ux4g-text-primary"
                        aria-hidden="true"
                      >
                        description
                      </span>
                      <h3 className="ux4g-fs-12 ux4g-fw-bold ux4g-text-neutral-secondary">
                        TND-2025-0092 · Supply of Medical Equipment
                      </h3>
                    </div>
                    <div className="ux4g-d-flex ux4g-inline-gap-l">
                      <a
                        className="ux4g-text-link-sm ux4g-fs-12 ux4g-fw-medium"
                        href="#"
                      >
                        View Draft
                      </a>
                      <a
                        className="ux4g-text-link-sm ux4g-fs-12 ux4g-fw-medium"
                        href="#"
                      >
                        Edit
                      </a>
                    </div>
                  </div>
                </div>
                <div className="ux4g-bb ux4g-border-neutral-subtle ">
                  <div className="ux4g-px-m ux4g-py-m ">
                    <div className="ux4g-row">
                      <div className="ux4g-col-3">
                        <span className="ux4g-fs-12 ux4g-fw-bold ux4g-text-neutral-secondary">
                          Tender Reference
                        </span>
                      </div>
                      <div className="ux4g-col-9">
                        <span className="ux4g-fs-12 ux4g-text-neutral-secondary ux4g-fw-regular">
                          TND-2025-0092
                        </span>
                      </div>
                    </div>
                  </div>
                </div>
                <div className="ux4g-bb ux4g-border-neutral-subtle">
                  <div className="ux4g-px-m ux4g-py-m ">
                    <div className="ux4g-row">
                      <div className="ux4g-col-3">
                        <span className="ux4g-fs-12 ux4g-fw-bold ux4g-text-neutral-secondary">
                          Document Type
                        </span>
                      </div>
                      <div className="ux4g-col-9">
                        <span className="ux4g-fs-12 ux4g-text-neutral-secondary ux4g-fw-regular">
                          Request for Proposal (RFP)
                        </span>
                      </div>
                    </div>
                  </div>
                </div>
                <div className="ux4g-bb ux4g-border-neutral-subtle">
                  <div className="ux4g-px-m ux4g-py-m ">
                    <div className="ux4g-row">
                      <div className="ux4g-col-3">
                        <span className="ux4g-fs-12 ux4g-fw-bold ux4g-text-neutral-secondary">
                          Procurement Title
                        </span>
                      </div>
                      <div className="ux4g-col-9">
                        <span className="ux4g-fs-12 ux4g-text-neutral-secondary ux4g-fw-regular">
                          Supply of Medical Equipment to District Hospitals
                        </span>
                      </div>
                    </div>
                  </div>
                </div>
                <div className="ux4g-bb ux4g-border-neutral-subtle">
                  <div className="ux4g-px-m ux4g-py-m ">
                    <div className="ux4g-row">
                      <div className="ux4g-col-3">
                        <span className="ux4g-fs-12 ux4g-fw-bold ux4g-text-neutral-secondary">
                          Ministry / Department
                        </span>
                      </div>
                      <div className="ux4g-col-9">
                        <span className="ux4g-fs-12 ux4g-text-neutral-secondary ux4g-fw-regular">
                          Ministry of Health & Family Welfare
                        </span>
                      </div>
                    </div>
                  </div>
                </div>
                <div>
                  <div className="ux4g-px-m ux4g-py-m ">
                    <div className="ux4g-row">
                      <div className="ux4g-col-3">
                        <span className="ux4g-fs-12 ux4g-fw-bold ux4g-text-neutral-secondary">
                          Category
                        </span>
                      </div>
                      <div className="ux4g-col-9">
                        <span className="ux4g-fs-12 ux4g-text-neutral-secondary ux4g-fw-regular">
                          Goods & Services
                        </span>
                      </div>
                    </div>
                  </div>
                </div>
              </div>
            </div>
          </div>
        </section>

        {/* Guidance */}
        <aside className="ux4g-col-4 ">
          <GuidanceCard
            list={[
              "DOCX preserves edit history",
              "PDF/A is archival format",
              "SHA-256 ensures tamper detection",
            ]}
          />
          <HistoryCard />
        </aside>
      </div>
    </>
  );
};

export default FinalizeStep;

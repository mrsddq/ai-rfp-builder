import React from "react";
import FileUpload from "../../components/common/FileUpload";
import RecentTable from "./RecentTable";
import AppTopbar from "../../components/common/AppTopbar";

const AiReview = () => {
  return (
    <div className="page-content ux4g-p-l">
      <div className="ux4g-container">
        <div className="ux4g-py-l">
          <h2 className="ux4g-heading-xs-default ux4g-text-neutral-secondary">
            AI Compliance Review
          </h2>
          <p className="ux4g-fs-14 ux4g-fw-regular ux4g-my-xs ux4g-text-neutral-secondary">
            Our AI checks for missing mandatory clauses (GFR 2017, CVC, DoE
            Manuals), ambiguous terms, evaluation criteria gaps, and structural
            issues — with citations from authoritative sources.
          </p>
          <div className="ux4g-fs-12 ux4g-fw-medium ux4g-text-neutral-secondary ux4g-mt-s">
            What AI Review give you
          </div>
          <div className="ux4g-d-flex ux4g-inline-gap-xs ux4g-my-xs">
            <span className="ux4g-tag-outline-neutral">
              <span
                className="material-symbols-outlined ux4g-fs-16"
                aria-hidden="true"
              >
                error_outline
              </span>
              Mandatory Clauses
            </span>
            <span className="ux4g-tag-outline-neutral">
              <span
                className="material-symbols-outlined ux4g-fs-16"
                aria-hidden="true"
              >
                error_outline
              </span>
              Ambiguities
            </span>
            <span className="ux4g-tag-outline-neutral">
              <span
                className="material-symbols-outlined ux4g-fs-16"
                aria-hidden="true"
              >
                error_outline
              </span>
              Improvement hints
            </span>
          </div>
          {/* File Upload  */}
          <div className="ux4g-border ux4g-radius-m ux4g-p-l ux4g-mt-l ux4g-bg-neutral-elevated">
            <h3 className="ux4g-heading-xs-default ux4g-text-neutral-secondary">
              Upload the Document
            </h3>
            <p className="ux4g-fs-14 ux4g-fw-regular ux4g-mb-m ux4g-text-neutral-secondary">
              Upload a document and let AI find compliance issues, ambiguities,
              and gaps
            </p>
            <FileUpload />
          </div>
          <div>
            <h3
              id="recently-reviewed-heading"
              className="ux4g-heading-xs-default ux4g-my-m ux4g-text-neutral-secondary"
            >
              Recently reviewed
            </h3>
            <RecentTable />
          </div>
        </div>
      </div>
    </div>
  );
};

export default AiReview;

import React from "react";
import GuidanceCard from "../GuidanceCard";
import SummaryCard from "../SummaryCard";
import Title from "../Title";
import ComplianceItem from "../ComplianceItem";
const complianceData = [
  {
    id: 1,
    status: "Critical",
    tag: "GFR 2017",
    ref: "Rule 149 & 154",
    desc: "Earnest Money Deposit (EMD) amount and form of deposit are not explicitly stated in the RFP. GFR mandates that NIT/RFP documents specify EMD value, acceptable instruments (DD, BG, FDR), and exemption conditions for MSMEs.",
    recommend:
      "Add a dedicated EMD clause specifying: (a) EMD amount of ₹4.75 Cr (≈5% of estimated value), (b) acceptable instruments — Account Payee DD, FDR, or Bank Guarantee from a scheduled bank, (c) MSME/NSIC-registered bidders are exempt per GFR 154(vi).",
  },
  {
    id: 2,
    status: "Warning",
    tag: "GFR 2017",
    ref: "OM F.No.6/18/2019-PPD dated 25.07.2022",
    desc: "The RFP does not include a mandatory two-bid system (Technical + Financial bids in separate sealed envelopes/packets) as required by Department of Expenditure instructions for procurements above ₹50 Cr using QCBS.",
    recommend:
      "Restructure the bid submission process into two clearly separated covers: Cover I — Technical Bid (capability, methodology, experience, certifications) and Cover II — Financial Bid (to be opened only for technically qualified bidders who meet minimum technical score threshold of 70%).",
  },
  {
    id: 3,
    status: "Critical",
    tag: "GFR 2017",
    ref: "Rule 149 & 154",
    desc: "Earnest Money Deposit (EMD) amount and form of deposit are not explicitly stated in the RFP. GFR mandates that NIT/RFP documents specify EMD value, acceptable instruments (DD, BG, FDR), and exemption conditions for MSMEs.",
    recommend:
      "Add a dedicated EMD clause specifying: (a) EMD amount of ₹4.75 Cr (≈5% of estimated value), (b) acceptable instruments — Account Payee DD, FDR, or Bank Guarantee from a scheduled bank, (c) MSME/NSIC-registered bidders are exempt per GFR 154(vi).",
  },
];

const ComplianceStep = () => {
  return (
    <>
      <div className="stepper-content ux4g-row">
        <section className="ux4g-col-8">
          <div className="ux4g-px-l">
            <Title
              heading="Step 6: Compliance"
              subHeading="7 of 8 steps complete · 6 steps done"
            />

            {/* Main Content */}
            <div className="ux4g-mb-xl">
              <div className="ux4g-row ux4g-gutter-l">
                {/* Overall Compliance */}
                <div className="ux4g-col-6">
                  <div className="ux4g-border ux4g-radius-m ux4g-px-m ux4g-py-s ux4g-bg-neutral-elevated">
                    <div className="ux4g-title-l-strong">
                      80
                      <span className="ux4g-fs-14 ux4g-fw-semibold ux4g-ml-2xs">
                        %
                      </span>
                    </div>

                    <div className="ux4g-mt-2xs">
                      <p className="ux4g-fs-12 ux4g-fw-medium ux4g-text-neutral-secondary ">
                        Overall Compliance
                      </p>

                      <p className="ux4g-fs-11 ux4g-fw-medium ux4g-text-neutral-tertiary ux4g-mb-none">
                        Resolve findings to improve
                      </p>
                    </div>
                  </div>
                </div>

                {/* Another Metric */}
                <div className="ux4g-col-6">
                  <div className="ux4g-border ux4g-radius-m ux4g-px-m ux4g-py-s ux4g-bg-neutral-elevated">
                    <div className="ux4g-title-l-strong ux4g-text-error">
                      7
                    </div>

                    <div className="ux4g-mt-2xs">
                      <p className="ux4g-fs-12 ux4g-fw-medium ux4g-text-neutral-secondary">
                        Findings to resolve
                      </p>

                      <p className="ux4g-fs-11 ux4g-fw-medium ux4g-text-neutral-tertiary ux4g-mb-none">
                        1 critical · 3 warnings · 3 info
                      </p>
                    </div>
                  </div>
                </div>
              </div>
              <div className="ux4g-border ux4g-border-error ux4g-radius-m ux4g-bg-error-soft ux4g-mt-m">
                <div className="ux4g-card-body">
                  <p className="ux4g-d-flex ux4g-inline-gap-s ux4g-text-error ux4g-fw-medium ux4g-fs-12">
                    <span
                      aria-hidden="true"
                      className="material-symbols-outlined ux4g-fs-18 ux4g-text-error-default"
                    >
                      warning_amber
                    </span>
                    7 critical issues unresolved. You may proceed, but critical
                    compliance gaps could delay publication or attract CVC
                    observations.
                  </p>
                </div>
              </div>
            </div>

            <div>
              {complianceData.map((item, index) => (
                <ComplianceItem
                  key={item.id}
                  item={item}
                  serialNumber={index + 1}
                />
              ))}
            </div>
          </div>
        </section>

        {/* Guidance */}
        <aside className="ux4g-col-4 ">
          <GuidanceCard
            list={[
              "Critical findings must be resolved or overridden",
              "Each override requires written justification",
              "Audit trail captures every decision",
            ]}
          />
          <SummaryCard />
        </aside>
      </div>
    </>
  );
};

export default ComplianceStep;

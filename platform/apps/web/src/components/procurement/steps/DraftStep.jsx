import React from "react";
import GuidanceCard from "../GuidanceCard";
import SummaryCard from "../SummaryCard";
import Title from "../Title";

const DraftStep = () => {
  return (
    <>
      <div className="stepper-content ux4g-row">
        <section className="ux4g-col-8">
          <div className="ux4g-px-l">
            <Title
              heading="Step 5: Draft"
              subHeading="6 of 8 steps complete · 5 steps done"
            />

            {/* Main Content */}
            <div className="ux4g-mb-xl">
              <div className="ux4g-border ux4g-radius-m">
                <div className="ux4g-bb">
                  <div className="ux4g-d-flex ux4g-jc-between ux4g-ai-center ux4g-px-s ux4g-py-s">
                    <h2 className="ux4g-fs-16 ux4g-fw-bold ux4g-text-neutral-secondary">
                      RFP Draft
                    </h2>
                    <button className="ux4g-btn-outline-primary ux4g-btn-sm">
                      Edit
                    </button>
                  </div>
                </div>
                <div className="draft-container ux4g-p-xl">
                  <h1 className="ux4g-fs-24">
                    Request for Proposal (RFP) ONLINE TENDER FOR SUPPLY OF
                    NEONATE STRETCHER WITH EQUIPMENTS – 440 Nos.
                  </h1>
                </div>
              </div>
            </div>
          </div>
        </section>

        {/* Guidance */}
        <aside className="ux4g-col-4 ">
          <GuidanceCard
            list={[
              "Every clause carries citation & confidence",
              "Click citations to verify source",
              "Edit or remove low-confidence sections",
            ]}
          />
          <SummaryCard />
        </aside>
      </div>
    </>
  );
};

export default DraftStep;

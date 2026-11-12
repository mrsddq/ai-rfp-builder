import React from "react";
import AiIcon from "../../../assets/icon/ai-icon.svg";
import Title from "../Title";
import GuidanceCard from "../GuidanceCard";
import SummaryCard from "../SummaryCard";
import AIQuestionnaire from "../AIQuestionnaire";
import requirementQuestions from "../../../data/requirementQuestions";

const RequirementsStep = () => {
  const handleAnswerChange = (answer) => {
    console.log("Question answered:", answer);
  };
  return (
    <>
      <div className="stepper-content ux4g-row">
        <section className="ux4g-col-8">
          <div className="ux4g-px-l">
            <Title
              heading="Step 4: Requirements"
              subHeading="4 of 8 steps complete · 3 steps done"
            />

            {/* Main Content */}
            <div className="ux4g-mb-xl">
              <div className="ux4g-card ux4g-border ux4g-border-success ux4g-radius-m ux4g-bg-success-soft">
                <div className="ux4g-card-body">
                  <div className="ux4g-pb-2xs ux4g-text-neutral-secondary ux4g-fw-medium ux4g-fs-12">
                    Medical equipment RFP · Scope, Eligibility, Timelines &
                    Evaluation
                  </div>
                  <p className="ux4g-mb-none ux4g-text-neutral-tertiary ux4g-fw-medium ux4g-fs-12">
                    Please answer all questions asked by the AI. AI may
                    recalibrate and add more questions.
                  </p>
                </div>
              </div>
            </div>
            {/* Questionare Section */}
            <div className="ux4g-border ux4g-radius-m ux4g-bg-neutral-elevated ux4g-p-s ux4g-mb-2xl">
              <AIQuestionnaire
                questions={requirementQuestions}
                onAnswerChange={handleAnswerChange}
              />
            </div>
          </div>
        </section>

        {/* Guidance */}
        <aside className="ux4g-col-4">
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
    </>
  );
};

export default RequirementsStep;

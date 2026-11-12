import React, { useState } from "react";
import BriefStep from "../../components/procurement/steps/BriefStep";
import DocumentTemplateStep from "../../components/procurement/steps/DocumentTemplateStep";
import Stepper from "../../components/procurement/Stepper";
import StepNavigation from "../../components/procurement/StepNavigation";
import TopBar from "../../components/procurement/TopBar";
import KnowledgeBaseStep from "../../components/procurement/steps/KnowledgeBaseStep";
import RequirementsStep from "../../components/procurement/steps/RequirementsStep";
import ReferencesStep from "../../components/procurement/steps/ReferencesStep";
import DraftStep from "../../components/procurement/steps/DraftStep";
import ComplianceStep from "../../components/procurement/steps/ComplianceStep";
import FinalizeStep from "../../components/procurement/steps/FinalizeStep";
import AppTopbar from "../../components/common/AppTopbar";

const STEPS = [
  "Brief",
  "Document & Template",
  "Knowledge Base",
  "Requirements",
  "References",
  "Draft",
  "Compliance",
  "Finalize",
];
const initialFormData = {
  // Step 1
  briefMode: "type",
  brief: "",
  briefFiles: [],
  title: "",
  ministry: "",
  estimatedValue: "",
  sector: "",
  platform: "",
  geographicalScope: "",
  category: "",

  // Step 2
  documentType: "",
  // template: "",
  // language: "",
  // outputFormat: "",

  // Step 3
  knowledgeSources: [],
  additionalContext: "",

  // Step 4
  requirements: [],

  // Step 5
  references: [],

  // Step 6
  draftInstructions: "",
  tone: "Formal",
  wordLimit: "",

  // Step 7
  complianceFrameworks: [],
  complianceNotes: "",

  // Step 8
  approver: "",
  approvalStatus: "Pending",
  finalComments: "",
};

const ReviewSteps = () => {
  const [currentStep, setCurrentStep] = useState(1);
  const [formData, setFormData] = useState(initialFormData);
  const [completedSteps, setCompletedSteps] = useState([]);
  const [errors, setErrors] = useState({});
  const [saved, setSaved] = useState(false);

  const validateStep = (step) => {
    const nextErrors = {};

    if (step === 1) {
      // Procurement brief
      if (formData.briefMode === "type") {
        if (!formData.brief.trim()) {
          nextErrors.brief = "Procurement brief is required.";
        }
      }

      if (formData.briefMode === "upload") {
        if (!formData.briefFiles?.length) {
          nextErrors.briefFiles = "Please upload at least one brief document.";
        }
      }

      // Procurement title
      if (!formData.title.trim()) {
        nextErrors.title = "Procurement title is required.";
      }

      // Estimated value
      if (!formData.estimatedValue || Number(formData.estimatedValue) <= 0) {
        nextErrors.estimatedValue = "Enter a valid estimated value.";
      }

      // Sector
      if (!formData.sector) {
        nextErrors.sector = "Sector is required.";
      }

      // Platform
      if (!formData.platform) {
        nextErrors.platform = "Procurement platform is required.";
      }

      // Geographical scope
      if (!formData.geographicalScope) {
        nextErrors.geographicalScope = "Geographical scope is required.";
      }

      // Category
      if (!formData.category) {
        nextErrors.category = "Category is required.";
      }
    }

    if (step === 2) {
      if (!formData.documentType) {
        nextErrors.documentType = "Document type is required.";
      }

      // if (!formData.template) {
      //   nextErrors.template = "Template is required.";
      // }

      // if (!formData.language) {
      //   nextErrors.language = "Language is required.";
      // }

      // if (!formData.outputFormat) {
      //   nextErrors.outputFormat = "Output format is required.";
      // }
    }

    // if (step === 3) {
    //   if (!formData.knowledgeSources?.length) {
    //     nextErrors.knowledgeSources = "Select at least one knowledge source.";
    //   }
    // }

    // if (step === 4) {
    //   if (!formData.requirements?.length) {
    //     nextErrors.requirements = "Add at least one requirement.";
    //   }
    // }

    // if (step === 5) {
    //   if (!formData.references?.length) {
    //     nextErrors.references = "Add at least one reference.";
    //   }
    // }

    // if (step === 6) {
    //   if (!formData.draftInstructions.trim()) {
    //     nextErrors.draftInstructions = "Draft instructions are required.";
    //   }
    // }

    // if (step === 7) {
    //   if (!formData.complianceFrameworks?.length) {
    //     nextErrors.complianceFrameworks =
    //       "Select at least one compliance framework.";
    //   }
    // }

    // if (step === 8) {
    //   if (!formData.approver) {
    //     nextErrors.approver = "Approver is required.";
    //   }

    //   if (!formData.approvalStatus) {
    //     nextErrors.approvalStatus = "Approval status is required.";
    //   }
    // }

    return nextErrors;
  };

  const updateForm = (updates) => {
    setFormData((previous) => ({
      ...previous,
      ...updates,
    }));

    setSaved(false);

    // Clear errors for fields being changed
    setErrors((previous) => {
      const nextErrors = { ...previous };

      Object.keys(updates).forEach((field) => {
        delete nextErrors[field];
      });

      return nextErrors;
    });
  };

  const markStepComplete = (step) => {
    setCompletedSteps((previous) => {
      if (previous.includes(step)) {
        return previous;
      }

      return [...previous, step];
    });
  };

  const handleNext = () => {
    console.log("Handle Next Save:", formData);
    const validationErrors = validateStep(currentStep);

    setErrors(validationErrors);

    if (Object.keys(validationErrors).length > 0) {
      window.scrollTo({
        top: 0,
        behavior: "smooth",
      });

      return;
    }

    markStepComplete(currentStep);

    if (currentStep < STEPS.length) {
      setCurrentStep((previous) => previous + 1);

      window.scrollTo({
        top: 0,
        behavior: "smooth",
      });
    }
  };

  const handlePrevious = () => {
    if (currentStep > 1) {
      setCurrentStep((previous) => previous - 1);
      window.scrollTo({
        top: 0,
        behavior: "smooth",
      });
    }
  };

  const handleStepClick = (step) => {
    // Only allow already completed steps or current step.
    if (step === currentStep || completedSteps.includes(step)) {
      setCurrentStep(step);
    }
  };

  const handleSaveDraft = () => {
    // Replace with API request.
    console.log("Saving procurement:", formData);

    localStorage.setItem("procurement-draft", JSON.stringify(formData));

    setSaved(true);
  };
  const renderStep = () => {
    switch (currentStep) {
      case 1:
        return (
          <BriefStep data={formData} updateForm={updateForm} errors={errors} />
        );

      case 2:
        return (
          <DocumentTemplateStep
            data={formData}
            updateForm={updateForm}
            errors={errors}
          />
        );

        case 3:
          return (
            <KnowledgeBaseStep
              data={formData}
              updateForm={updateForm}
              errors={errors}
            />
          );

        case 4:
          return (
            <RequirementsStep
              data={formData}
              updateForm={updateForm}
              errors={errors}
            />
          );

        case 5:
          return (
            <ReferencesStep
              data={formData}
              updateForm={updateForm}
              errors={errors}
            />
          );

        case 6:
          return (
            <DraftStep
              data={formData}
              updateForm={updateForm}
              errors={errors}
            />
          );

        case 7:
          return (
            <ComplianceStep
              data={formData}
              updateForm={updateForm}
              errors={errors}
            />
          );

        case 8:
          return (
            <FinalizeStep
              data={formData}
              updateForm={updateForm}
              errors={errors}
            />
          );

      default:
        return null;
    }
  };

  return (
    <>
      {/* Stepper Wizard  */}
      <Stepper
        steps={STEPS}
        currentStep={currentStep}
        completedSteps={completedSteps}
        onStepClick={handleStepClick}
      />

      {/* Steps Content  */}
      <main className="ux4g-container ux4g-pb-2xl">
        <div className="ux4g-m-auto ux4g-py-xl">
          {renderStep()}
        </div>
      </main>

      {/* Bottom navigation */}
      <StepNavigation
        currentStep={currentStep}
        totalSteps={STEPS.length}
        saved={saved}
        onPrevious={handlePrevious}
        onNext={handleNext}
        onSave={handleSaveDraft}
      />
    </>
  );
};

export default ReviewSteps;

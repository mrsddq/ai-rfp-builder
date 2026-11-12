const requirementQuestions = [
  {
    id: "equipment_count",
    type: "single_choice",
    question: "How many equipment in total?",
    description:
      "Include a total number for primary and secondary distribution sites.",
    progress: {
      current: 8,
      total: 8,
    },
    options: [
      {
        id: "500",
        label: "500",
      },
      {
        id: "1000",
        label: "1000",
      },
      {
        id: "1500",
        label: "1500",
      },
      {
        id: "2000",
        label: "2000",
      },
      {
        id: "2500",
        label: "2500",
      },
    ],
  },

  {
    id: "draft_details",
    type: "info",
    question: "The final draft requires few more details to be complete",
    description:
      "Please answer few more (8) questions to get a comprehensive draft.",
  },

  {
    id: "delivery_installation",
    type: "multi_choice",
    question: "What is the expected mode of delivery and installation?",
    progress: {
      current: 1,
      total: 8,
    },
    options: [
      {
        id: "delivery_only",
        label: "Delivery only — installation by government staff",
      },
      {
        id: "vendor_installation",
        label: "Delivery, installation & commissioning by vendor",
      },
      {
        id: "turnkey",
        label: "Turnkey — including civil/infrastructure readiness",
      },
    ],

    allowOther: true,

    otherPlaceholder: "If other, then specify manually",
  },

  {
    id: "installation_timeline",
    type: "single_choice",
    question: "What is the expected installation timeline?",
    progress: {
      current: 2,
      total: 8,
    },

    options: [
      {
        id: "30_days",
        label: "Within 30 days",
      },
      {
        id: "60_days",
        label: "Within 60 days",
      },
      {
        id: "90_days",
        label: "Within 90 days",
      },
    ],
  },

  {
    id: "special_requirements",
    type: "text",

    question: "Are there any special requirements?",

    description:
      "Please provide any additional requirements for this procurement.",

    progress: {
      current: 3,
      total: 8,
    },

    placeholder: "Type your answer or pick a suggested option",

    maxLength: 500,
  },
];

export default requirementQuestions;

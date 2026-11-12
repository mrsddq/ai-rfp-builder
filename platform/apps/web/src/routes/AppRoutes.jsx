import React from "react";
import { Route, Routes } from "react-router-dom";
import Dashboard from "../pages/dashboard/Dashboard";
import NewProcurement from "../pages/procurement/NewProcurement";
import KnowledgeCorpus from "../pages/knowledge-corpus/KnowledgeCorpus";
import AiReview from "../pages/ai-review/AiReview";
import AppLayout from "../layouts/AppLayout";
import NewReview from "../pages/ai-review/NewReview";
import ReviewSteps from "../pages/ai-review/ReviewSteps";
import TopbarLayout from "../layouts/TopbarLayout";

const AppRoutes = () => {
  return (
    <>
      <Routes>
        {/* Sidebar Included pages */}
        <Route element={<AppLayout />}>
          <Route path="/" element={<Dashboard />} />
          <Route path="/knowledge-corpus" element={<KnowledgeCorpus />} />
          <Route path="/ai-review" element={<AiReview />} />
          <Route path="/ai-review/new" element={<NewReview />} />
          <Route path="/ai-review/new-draft" element={<ReviewSteps />} />


          {/* 404 / fallback */}
          <Route path="*" element={<Dashboard />} />
        </Route>

        {/* Procurement workflow */}
        {/* <Route path="/procurement/new" element={<NewProcurement />} /> */}
        {/* Topbar only pages */}
      <Route element={<TopbarLayout />}>
        <Route path="/procurement/new" element={<NewProcurement />} />
      </Route>
      </Routes>
    </>
  );
};

export default AppRoutes;

import React from "react";
import Sidebar from "../../components/common/Sidebar";
import { useNavigate } from "react-router-dom";
import AppTopbar from "../../components/common/AppTopbar";
import StatsCard from "./StatsCard";
import DataTable from "./DataTable";
const overviewStats = [
  {
    id: 1,
    title: "Total Tenders Created",
    count: 174,
    stats: "86 completed · 88 in progress",
    duration: "+18 this month",
    scope: 1,
    icon: "description",
    iconBg: "primary-strong",
  },
  {
    id: 2,
    title: "Incomplete",
    count: 3,
    stats: "Drafts awaiting completion",
    duration: "6 not started",
    scope: null,
    icon: "checklist",
    iconBg: "secondary-strong",
  },
  {
    id: 3,
    title: "Under Compliance",
    count: 4,
    stats: "Avg. review time: 4.2 days",
    duration: "+6 this week",
    scope: 1,
    icon: "access_time",
    iconBg: "info-strong",
  },
  {
    id: 4,
    title: "Requires Attention",
    count: 2,
    stats: "Action needed within 48 hrs",
    duration: "−3 resolved today",
    scope: 2,
    icon: "report_problem",
    iconBg: "error-strong",
  },
];

const Dashboard = () => {
  return (

      <div className="page-content ux4g-p-l">
        <div className="ux4g-mb-m">
          <h2 className="ux4g-heading-xs-strong ux4g-text-neutral-primary">
            Overview
          </h2>
          <p className="ux4g-label-s-default ux4g-text-neutral-tertiary">
            FY 2024-25 · Last updated 15 Jul 2025
          </p>
        </div>
        <div className="ux4g-row ux4g-mb-m">
          {overviewStats?.map((item) => (
            <StatsCard key={item?.id} item={item} />
          ))}
        </div>
        <div className="ux4g-my-s">
          <h3 className="ux4g-fs-16 ux4g-fw-semibold ux4g-text-neutral-secondary">
            Tenders
          </h3>
          <div className="ux4g-my-m ux4g-d-flex ux4g-ai-center ux4g-jc-between">
            <div className="ux4g-search-s ux4g-w-25">
              <div className="ux4g-search">
                <i
                  aria-hidden="true"
                  className="ux4g-icon-outlined ux4g-search-leading-icon ux4g-text-neutral-secondary"
                >
                  search
                </i>
                <input
                  aria-label="Search tenders"
                  className="ux4g-search-input ux4g-fs-14 ux4g-fw-regular"
                  placeholder="Search for..."
                  type="text"
                />
                <div className="ux4g-search-actions">
                  <button
                    aria-label="Clear search"
                    className="ux4g-search-action-btn ux4g-search-clear"
                    type="button"
                  >
                    <span aria-hidden="true" className="ux4g-icon-outlined">
                      close
                    </span>
                  </button>
                </div>
              </div>
            </div>
            <div className="ux4g-d-flex ux4g-inline-gap-s">
              <button className="ux4g-btn ux4g-btn-primary ux4g-btn-sm">
                All
              </button>
              <button className="ux4g-btn ux4g-btn-outline-primary ux4g-btn-sm">
                Incomplete
              </button>
              <button className="ux4g-btn ux4g-btn-outline-primary ux4g-btn-sm">
                Approved
              </button>
              <button className="ux4g-btn ux4g-btn-outline-primary ux4g-btn-sm">
                Under Compliance
              </button>
            </div>
          </div>
          <DataTable />
        </div>
      </div>
  );
};

export default Dashboard;

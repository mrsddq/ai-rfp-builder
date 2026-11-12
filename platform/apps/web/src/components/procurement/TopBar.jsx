import React from "react";
import { Link } from "react-router-dom";

const TopBar = () => {
  return (
    <div className="ux4g-container-fluid ux4g-bb ux4g-border-neutral-subtle ux4g-bg-neutral">
      <header className="topbar ux4g-d-flex ux4g-jc-between ux4g-ai-center">
        <div className="ux4g-d-flex ux4g-inline-gap-m">
          <Link
            to="/"
            className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-xs ux4g-fs-12"
          >
            <span
              className="material-symbols-outlined ux4g-fs-18"
              aria-hidden="true"
            >
              arrow_back
            </span>
            Back
          </Link>
          <nav aria-label="Breadcrumb" className="ux4g-breadcrumb ux4g-breadcrumb-divider">
            <ol className="ux4g-breadcrumb-list ux4g-d-flex ux4g-ai-center ux4g-wrap">
              <li className="ux4g-breadcrumb-item ux4g-d-flex ux4g-ai-center">
                <Link
                  className="ux4g-breadcrumb-link ux4g-d-flex ux4g-ai-center ux4g-inline-gap-xs ux4g-fs-16 ux4g-fw-medium"
                  to="/"
                >
                  <span
                    className="material-symbols-outlined ux4g-fs-18"
                    aria-hidden="true"
                  >
                    home
                  </span>
                  Dashboard
                </Link>
              </li>
              <li
                aria-current="page"
                className="ux4g-breadcrumb-item active ux4g-fs-16 ux4g-fw-medium"
              >
                New Draft Creation
              </li>
            </ol>
          </nav>
        </div>
        <div className="ux4g-d-flex ux4g-inline-gap-s">
          <span className="ux4g-tag-tonal-warning ux4g-tag-s">Draft</span>
          <span className="ux4g-body-s-default ux4g-text-neutral-tertiary">
            Auto-saved 2 min ago
          </span>
        </div>
      </header>
    </div>
  );
};

export default TopBar;

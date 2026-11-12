import React, { useState } from "react";
import { Link, useLocation, useNavigate } from "react-router-dom";
import auditPopoverConfig from "../../data/auditPopoverConfig.json";

const AppTopbar = () => {
  const location = useLocation();
  const navigate = useNavigate();
  const [openLog, setOpenLog] = useState(false);

  const topbarConfig = {
    "/": {
      type: "dashboard",
      search: true,
      action: {
        label: "+ New Draft",
        path: "/procurement/new",
      },
    },

    "/knowledge-corpus": {
      type: "title",
      title: "Knowledge Corpus",
    },

    "/ai-review": {
      type: "title",
      title: "AI Review",
    },

    "/ai-review/new": {
      type: "breadcrumb",
      // backPath: "/ai-review",
      breadcrumbs: [
        {
          label: "AI Review",
          path: "/ai-review",
          // icon: "home",
        },
        {
          label: "New Review",
        },
      ],
    },
    "/ai-review/new-draft": {
      type: "breadcrumb",
      breadcrumbs: [
        {
          label: "AI Review",
          path: "/ai-review",
          // icon: "home",
        },
        {
          label: "New Draft Creation",
        },
      ],
    },

    "/procurement/new": {
      type: "breadcrumb",
      backPath: "/",
      breadcrumbs: [
        {
          label: "Dashboard",
          path: "/",
          icon: "home",
        },
        {
          label: "New Draft Creation",
        },
      ],
      status: {
        label: "Draft",
        variant: "warning",
        message: "Auto-saved 2 min ago",
      },
      audit: {
        label: "Audit Log",
      },
    },
  };

  const config = topbarConfig[location.pathname];

  const handleAction = () => {
    if (config?.action?.path) {
      navigate(config.action.path);
    }
  };

  if (!config) {
    return null;
  }

  const handleAudit = () => {
    setOpenLog(!openLog);
  };

  return (
    <div className="ux4g-container-fluid ux4g-bb ux4g-border-neutral-subtle ux4g-bg-neutral">
      <header className="topbar ux4g-d-flex ux4g-jc-between ux4g-ai-center">
        {/* Dashboard */}
        {config.type === "dashboard" && (
          <>
            <div className="ux4g-search-s ux4g-w-25">
              <div className="ux4g-search">
                <span
                  className="material-symbols-outlined ux4g-fs-14"
                  aria-hidden="true"
                >
                  search
                </span>

                <input
                  type="text"
                  aria-label="Search by type, file or code"
                  placeholder="Search by type, file or code"
                  className="ux4g-search-input ux4g-fs-14 ux4g-fw-regular"
                />
              </div>
            </div>

            <div className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-s">
              <button
                type="button"
                className="ux4g-btn-primary ux4g-btn-sm"
                onClick={handleAction}
              >
                {config.action.label}
              </button>
            </div>
          </>
        )}

        {/* Title Only */}
        {config.type === "title" && (
          <h2 className="ux4g-fs-20 ux4g-fw-semibold">{config.title}</h2>
        )}

        {/* Breadcrumb */}
        {config.type === "breadcrumb" && (
          <>
            <div className="ux4g-d-flex ux4g-inline-gap-m">
              {/* Back */}
              {config?.backPath && (
                <Link
                  to={config.backPath}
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
              )}

              {/* UX4G Breadcrumb */}
              <nav
                aria-label="Breadcrumb"
                className="ux4g-breadcrumb ux4g-breadcrumb-divider"
              >
                <ol className="ux4g-breadcrumb-list ux4g-d-flex ux4g-ai-center ux4g-wrap">
                  {config.breadcrumbs.map((breadcrumb, index) => {
                    const isLast = index === config.breadcrumbs.length - 1;

                    return (
                      <li
                        key={breadcrumb.label}
                        aria-current={isLast ? "page" : undefined}
                        className={`ux4g-breadcrumb-item ux4g-d-flex ux4g-ai-center ux4g-fs-16 ${
                          isLast ? "active" : ""
                        }`}
                      >
                        {isLast ? (
                          breadcrumb.label
                        ) : (
                          <Link
                            className="ux4g-breadcrumb-link ux4g-d-flex ux4g-ai-center ux4g-inline-gap-xs ux4g-fs-16 ux4g-fw-medium"
                            to={breadcrumb.path}
                          >
                            {breadcrumb.icon && (
                              <span
                                className="material-symbols-outlined ux4g-fs-18"
                                aria-hidden="true"
                              >
                                {breadcrumb.icon}
                              </span>
                            )}

                            {breadcrumb.label}
                          </Link>
                        )}
                      </li>
                    );
                  })}
                </ol>
              </nav>
            </div>

            {/* Status */}
            {config.status && (
              <div className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-l">
                <span
                  className={`ux4g-tag-tonal-${config.status.variant} ux4g-tag-s`}
                >
                  {config.status.label}
                </span>

                <span className="ux4g-body-s-default ux4g-text-neutral-tertiary">
                  {config.status.message}
                </span>
                <div className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-s">
                  <button
                    type="button"
                    className="ux4g-btn-outline-neutral ux4g-btn-sm"
                    onClick={handleAudit}
                  >
                    <span className="material-symbols-outlined ux4g-fs-14">
                      contract
                    </span>
                    {config.audit.label}
                  </button>
                </div>
              </div>
            )}
            {openLog && (
              <div className={auditPopoverConfig.popover.styling.container}>
                {/* Header */}
                <div className={auditPopoverConfig.popover.styling.headerPadding}>
                  <div className="ux4g-d-flex ux4g-jc-between ux4g-ai-center">
                    <div className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-xs">
                      <span className="material-symbols-outlined ux4g-fs-14">
                        {auditPopoverConfig.popover.icon}
                      </span>
                      <h3 className="ux4g-fs-14">
                        {auditPopoverConfig.popover.title}
                      </h3>
                    </div>
                    <span
                      className="material-symbols-outlined ux4g-fs-16 ux4g-cursor-pointer"
                      onClick={() => setOpenLog(false)}
                    >
                      {auditPopoverConfig.popover.closeIcon}
                    </span>
                  </div>
                </div>

                {/* Avatar Type Legend */}
                <div className={auditPopoverConfig.popover.styling.dividerClass}>
                  {auditPopoverConfig.avatarTypes.map((avatar) => (
                    <div
                      key={avatar.id}
                      className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-xs"
                    >
                      <div className={avatar.className}>
                        <span className="material-symbols-outlined ux4g-fs-12">
                          {avatar.icon}
                        </span>
                      </div>
                      {avatar.label}
                    </div>
                  ))}
                </div>

                {/* Audit Entries */}
                {auditPopoverConfig.auditEntries
                  .slice(0, auditPopoverConfig.pagination.maxEntriesShown)
                  .map((entry) => {
                    const avatarType = auditPopoverConfig.avatarTypes.find(
                      (a) => a.id === entry.type
                    );

                    return (
                      <div
                        key={entry.id}
                        className={auditPopoverConfig.popover.styling.entryPadding}
                      >
                        <div className="ux4g-d-flex ux4g-inline-gap-s">
                          <div className={avatarType?.className}>
                            <span className="material-symbols-outlined ux4g-fs-12">
                              {avatarType?.icon}
                            </span>
                          </div>
                          <div className="">
                            <h5 className="ux4g-fs-12 ux4g-fw-semibold ux4g-text-neutral-primary">
                              {entry.title}
                            </h5>
                            <div className="ux4g-fs-12 ux4g-fw-regular ux4g-text-neutral-secondary">
                              {entry.description}
                            </div>
                            <div className="ux4g-fs-11 ux4g-fw-medium ux4g-text-neutral-tertiary">
                              {entry.timestamp}
                            </div>
                          </div>
                        </div>
                      </div>
                    );
                  })}

                {/* Footer - View All */}
                {auditPopoverConfig.pagination.showViewAll && (
                  <div className={auditPopoverConfig.popover.styling.footerPadding}>
                    <div className="ux4g-text-link-sm ux4g-cursor-pointer">
                      {auditPopoverConfig.pagination.viewAllLabel}
                    </div>
                  </div>
                )}
              </div>
            )}
          </>
        )}
      </header>
    </div>
  );
};

export default AppTopbar;

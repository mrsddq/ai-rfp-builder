import React from "react";

const StatsCard = ({item}) => {
  return (
    <div className="ux4g-col-3">
      <div className="ux4g-border ux4g-radius-m ux4g-p-m ux4g-bg-neutral">
        <div className="ux4g-d-flex ux4g-jc-between ux4g-mb-xs">
          <span
            aria-hidden="true"
            className={`material-symbols-outlined ux4g-p-xs ux4g-radius-m ux4g-fs-18 ux4g-bg-${item?.iconBg}`}
          >
            {item?.icon}
          </span>
          <div>
            <span
              className={`ux4g-fs-12 ux4g-fw-medium ux4g-d-flex ux4g-ai-center ux4g-radius-full ux4g-px-xs ${
                item.scope === 1
                  ? "ux4g-text-success ux4g-bg-success-soft"
                  : item.scope === 2
                    ? "ux4g-text-error ux4g-bg-error-soft"
                    : "ux4g-text-neutral-secondary ux4g-bg-neutral-subtle"
              }`}
            >
              {item.scope !== null && (
                <span
                  aria-hidden="true"
                  className="material-symbols-outlined ux4g-fs-14"
                >
                  {item.scope === 1 ? "trending_up" : "trending_down"}
                </span>
              )}

              {item?.duration}
            </span>
          </div>
        </div>
        <div className="ux4g-mb-xs">
          <div className="ux4g-heading-m-strong">{item?.count}</div>
          <div className="ux4g-body-xs-default ux4g-text-neutral-secondary">
            {item?.title}
          </div>
        </div>
        <div className="overview-stats ux4g-pt-xs ux4g-fs-12 ux4g-text-neutral-tertiary">
          {item?.stats}
        </div>
      </div>
    </div>
  );
};

export default StatsCard;

import React from "react";

const Title = ({heading, subHeading}) => {
  return (
    <div className="ux4g-mb-l">
      <h2 className="ux4g-fs-14 ux4g-fw-semibold ux4g-text-neutral-primary">{heading}</h2>
      <p className="ux4g-fs-12 ux4g-fw-regular ux4g-text-neutral-tertiary">
        {subHeading}
      </p>
    </div>
  );
};

export default Title;

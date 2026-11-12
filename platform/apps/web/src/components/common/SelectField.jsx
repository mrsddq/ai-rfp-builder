import { Children, useEffect, useRef, useState } from "react";

function SelectField({
  value,
  onChange,
  placeholder = "Please select..",
  options = [],
  inputId,
  error = false,
  label,
  required = false,
  hint
}) {
  return (
    <>
      <div className="ux4g-form-group">
        <div
          className={`ux4g-input-container ${error ? "ux4g-input-error" : ""}`}
        >
          <label className="ux4g-fs-12 ux4g-fw-medium ux4g-mb-2xs" htmlFor={inputId}>
            {label}{" "}
            {required && (
              <span className="ux4g-text-error-default ux4g-ml-2xs">*</span>
            )}
          </label>
          <select
            value={value}
            onChange={(event) => onChange(event.target.value)}
            className="ux4g-input ux4g-w-100 ux4g-p-xs ux4g-fs-12 ux4g-fw-regular"
            id={inputId}
          >
            <option value="" disabled>
              {placeholder}
            </option>

            {options.map((option) => (
              <option key={option} value={option}>
                {option}
              </option>
            ))}
          </select>
          {hint && <p className="ux4g-fs-12">{hint}</p>}
          {/* Error Msg  */}
          {error && (
            <div className="ux4g-input-helper">
              <span className="ux4g-icon-outlined ux4g-input-helper-icon">
                error
              </span>

              <span className="ux4g-input-helper-text ux4g-fs-12">{error}</span>
            </div>
          )}
        </div>
      </div>
    </>
  );
}

export default SelectField;

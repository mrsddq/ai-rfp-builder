function FormField({
  label,
  type,
  required = false,
  hint,
  inputId,
  placeholder,
  value = "",
  onChange,
  error = false,
  children,
}) {
  const errorId = error ? `${inputId}-error` : undefined;

  return (
    <div
      className={`ux4g-input-container ux4g-input-md ${error ? "ux4g-input-error" : ""}`}
    >
      <label className="ux4g-label-m-default ux4g-mb-2xs" htmlFor={inputId}>
        {label}

        {required && (
          <span className="ux4g-text-error-default ux4g-ml-2xs">*</span>
        )}
      </label>

      {hint && <p className="ux4g-body-xs-default ux4g-text-neutral-tertiary">{hint}</p>}

      <div className="ux4g-input">
        <input
          className="ux4g-input-input ux4g-fs-12"
          id={inputId}
          type={type}
          value={value}
          onChange={(event) => onChange(event.target.value)}
          placeholder={placeholder}
          aria-required={required}
          aria-invalid={Boolean(error)}
          aria-describedby={errorId}
        />

        {children}
      </div>
      {/* Error Msg  */}
      {error && (
        <div className="ux4g-input-helper" id={errorId} role="alert">
          <span className="ux4g-icon-outlined ux4g-input-helper-icon" aria-hidden="true">
            error
          </span>

          <span className="ux4g-input-helper-text ux4g-fs-12">{error}</span>
        </div>
      )}
    </div>
  );
}

export default FormField;

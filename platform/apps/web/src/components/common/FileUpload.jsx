import { useRef, useState } from "react";

function FileUpload({
  required = false,
  accept = ".pdf,.doc,.docx,.jpg,.png",
  maxSizeMB = 10,
  multiple = true,
  hint,
  helperText,
  disabled = false,
  error = "",
  onChange,
}) {
  const inputRef = useRef(null);

  const [files, setFiles] = useState([]);
  const [isDragging, setIsDragging] = useState(false);
  const [internalError, setInternalError] = useState("");

  const displayError = error || internalError;

  const maxSize = maxSizeMB * 1024 * 1024;

  const acceptedExtensions = accept
    ? accept
        .split(",")
        .map((type) => type.trim().toLowerCase())
        .filter(Boolean)
    : [];

  const acceptedFileTypes = acceptedExtensions.length
    ? acceptedExtensions
        .map((type) => type.replace(".", "").toUpperCase())
        .join(" ")
    : "Supported files";

  /*
   * -----------------------------------------
   * File helpers
   * -----------------------------------------
   */

  const getFileExtension = (fileName) => {
    const parts = fileName.split(".");

    if (parts.length < 2) {
      return "";
    }

    return `.${parts.pop().toLowerCase()}`;
  };

  const getFileKey = (file) => {
    return `${file.name}-${file.size}-${file.lastModified}`;
  };

  /*
   * -----------------------------------------
   * Validation
   * -----------------------------------------
   */

  const validateFile = (file) => {
    if (!file) {
      return "Invalid file.";
    }

    if (file.size > maxSize) {
      return `${file.name} exceeds the maximum file size of ${maxSizeMB} MB.`;
    }

    const extension = getFileExtension(file.name);

    if (
      acceptedExtensions.length > 0 &&
      !acceptedExtensions.includes(extension)
    ) {
      return `${file.name} is not in the recommended format.`;
    }

    return "";
  };

  const validateFiles = (selectedFiles) => {
    if (!selectedFiles.length) {
      return required ? "Please upload at least one document." : "";
    }

    for (const file of selectedFiles) {
      const validationError = validateFile(file);

      if (validationError) {
        return validationError;
      }
    }

    return "";
  };

  /*
   * -----------------------------------------
   * Add files
   *
   * IMPORTANT:
   * This DOES NOT call the API.
   *
   * It only adds files to the local list.
   * -----------------------------------------
   */

  const addFiles = (fileList) => {
    let selectedFiles = Array.from(fileList || []);

    if (!selectedFiles.length) {
      return;
    }

    if (!multiple) {
      selectedFiles = selectedFiles.slice(0, 1);
    }

    const validationError = validateFiles(selectedFiles);

    if (validationError) {
      setInternalError(validationError);
      return;
    }

    setInternalError("");

    setFiles((previousFiles) => {
      const existingKeys = new Set(
        previousFiles.map((item) => getFileKey(item.file)),
      );

      const newFileItems = selectedFiles
        .filter((file) => !existingKeys.has(getFileKey(file)))
        .map((file) => ({
          id: `${getFileKey(file)}-${crypto.randomUUID()}`,
          file,

          /*
           * ready = selected locally,
           * but not submitted to backend yet.
           */
          status: "ready",

          error: "",
        }));

      const updatedFiles = multiple
        ? [...previousFiles, ...newFileItems]
        : newFileItems;

      onChange?.(updatedFiles.map((item) => item.file));

      return updatedFiles;
    });

    /*
     * Reset native input so the same file
     * can be selected again.
     */
    if (inputRef.current) {
      inputRef.current.value = "";
    }
  };

  /*
   * -----------------------------------------
   * Native input
   * -----------------------------------------
   */

  const handleInputChange = (event) => {
    addFiles(event.target.files);
  };

  /*
   * -----------------------------------------
   * Browse
   * -----------------------------------------
   */

  const handleBrowse = () => {
    if (disabled) {
      return;
    }

    inputRef.current?.click();
  };

  /*
   * -----------------------------------------
   * Drag & Drop
   * -----------------------------------------
   */

  const handleDragEnter = (event) => {
    event.preventDefault();
    event.stopPropagation();

    if (!disabled) {
      setIsDragging(true);
    }
  };

  const handleDragOver = (event) => {
    event.preventDefault();
    event.stopPropagation();

    if (!disabled) {
      setIsDragging(true);
    }
  };

  const handleDragLeave = (event) => {
    event.preventDefault();
    event.stopPropagation();

    if (event.currentTarget.contains(event.relatedTarget)) {
      return;
    }

    setIsDragging(false);
  };

  const handleDrop = (event) => {
    event.preventDefault();
    event.stopPropagation();

    setIsDragging(false);

    if (disabled) {
      return;
    }

    addFiles(event.dataTransfer.files);
  };

  /*
   * -----------------------------------------
   * Submit
   *
   * THIS is where the API is triggered.
   *
   * The actual API remains in the parent.
   * -----------------------------------------
   */

  const handleSubmit = async () => {
    if (!files.length || disabled) {
      return;
    }

    setInternalError("");

    const filesToSubmit = files.filter(
      (item) => item.status === "ready" || item.status === "error",
    );

    if (!filesToSubmit.length) {
      return;
    }

    // Show spinner only for files being submitted
    setFiles((previousFiles) =>
      previousFiles.map((item) => {
        const shouldSubmit = filesToSubmit.some(
          (submitItem) => submitItem.id === item.id,
        );

        if (!shouldSubmit) {
          return item;
        }

        return {
          ...item,
          status: "uploading",
          error: "",
        };
      }),
    );

    try {
      /*
       * -----------------------------------------
       * BACKEND API
       * -----------------------------------------
       */

      const formData = new FormData();

      filesToSubmit.forEach((item) => {
        formData.append("documents", item.file);
      });

      const response = await fetch("/api/documents/upload", {
        method: "POST",
        body: formData,
      });

      if (!response.ok) {
        throw new Error("Unable to upload documents.");
      }

      /*
       *  backend returns processed data,
       */
      const responseData = await response.json();

      console.log("Uploaded document response:", responseData);

      /*
       * -----------------------------------------
       * SUCCESS
       * -----------------------------------------
       */

      setFiles((previousFiles) =>
        previousFiles.map((item) => {
          const wasSubmitted = filesToSubmit.some(
            (submitItem) => submitItem.id === item.id,
          );

          if (!wasSubmitted) {
            return item;
          }

          return {
            ...item,
            status: "uploaded",
            error: "",
          };
        }),
      );
    } catch (submitError) {
      /*
       * -----------------------------------------
       * FAILURE
       * -----------------------------------------
       */

      setFiles((previousFiles) =>
        previousFiles.map((item) => {
          const wasSubmitted = filesToSubmit.some(
            (submitItem) => submitItem.id === item.id,
          );

          if (!wasSubmitted) {
            return item;
          }

          return {
            ...item,
            status: "error",
            error:
              submitError?.message || "This document could not be uploaded.",
          };
        }),
      );
    }
  };
  /*
   * -----------------------------------------
   * Retry individual file
   *
   * Retry uses the SAME parent API.
   * -----------------------------------------
   */

  const handleRetry = async (fileItem) => {
    if (disabled) {
      return;
    }

    // Show spinner
    setFiles((previousFiles) =>
      previousFiles.map((item) =>
        item.id === fileItem.id
          ? {
              ...item,
              status: "uploading",
              error: "",
            }
          : item,
      ),
    );

    try {
      /*
       * -----------------------------------------
       * RETRY API
       * -----------------------------------------
       */

      const formData = new FormData();

      formData.append("documents", fileItem.file);

      const response = await fetch("/api/documents/upload", {
        method: "POST",
        body: formData,
      });

      if (!response.ok) {
        throw new Error("Unable to upload document.");
      }

      const responseData = await response.json();

      console.log("Retry response:", responseData);

      /*
       * SUCCESS
       */
      setFiles((previousFiles) =>
        previousFiles.map((item) =>
          item.id === fileItem.id
            ? {
                ...item,
                status: "uploaded",
                error: "",
              }
            : item,
        ),
      );
    } catch (retryError) {
      /*
       * FAILURE
       */
      setFiles((previousFiles) =>
        previousFiles.map((item) =>
          item.id === fileItem.id
            ? {
                ...item,
                status: "error",
                error:
                  retryError?.message || "This document could not be uploaded.",
              }
            : item,
        ),
      );
    }
  };

  /*
   * -----------------------------------------
   * Remove
   * -----------------------------------------
   */

  const handleRemove = (id) => {
    setFiles((previousFiles) => {
      const updatedFiles = previousFiles.filter((item) => item.id !== id);

      onChange?.(updatedFiles.map((item) => item.file));

      return updatedFiles;
    });

    setInternalError("");

    if (inputRef.current) {
      inputRef.current.value = "";
    }
  };

  const handleRemoveAll = () => {
    setFiles([]);
    setInternalError("");

    onChange?.([]);

    if (inputRef.current) {
      inputRef.current.value = "";
    }
  };

  /*
   * -----------------------------------------
   * File size
   * -----------------------------------------
   */

  const formatFileSize = (bytes) => {
    if (bytes < 1024) {
      return `${bytes} B`;
    }

    if (bytes < 1024 * 1024) {
      return `${(bytes / 1024).toFixed(1)} KB`;
    }

    return `${(bytes / (1024 * 1024)).toFixed(2)} MB`;
  };

  /*
   * -----------------------------------------
   * Status
   * -----------------------------------------
   */

  const renderFileStatus = (fileItem) => {
    switch (fileItem.status) {
      case "uploading":
        return (
          <i
            className="ux4g-spinner-primary-full"
            aria-label="Uploading"
            role="status"
          />
        );

      case "uploaded":
        return (
          <span
            className="material-symbols-outlined ux4g-text-success ux4g-fs-20"
            aria-label="Uploaded successfully"
          >
            check_circle
          </span>
        );

      case "error":
        return (
          <button
            type="button"
            className="ux4g-btn ux4g-text-primary ux4g-btn-sm ux4g-file-upload-retry-btn"
            onClick={() => handleRetry(fileItem)}
            disabled={disabled}
          >
            <span
              className="material-symbols-outlined ux4g-fs-16"
              aria-hidden="true"
            >
              refresh
            </span>
            Retry
          </button>
        );

      default:
        return null;
    }
  };
  /*
   * -----------------------------------------
   * Render
   * -----------------------------------------
   */

  return (
    <div className="ux4g-form-group">
      <div
        className={`ux4g-input-container ${
          displayError ? "ux4g-input-error" : ""
        }`}
      >
        {hint && <p className="ux4g-fs-12">{hint}</p>}

        {/* Hidden input */}
        <input
          ref={inputRef}
          id="ux4g-file-upload"
          type="file"
          hidden
          accept={accept}
          multiple={multiple}
          disabled={disabled}
          onChange={handleInputChange}
        />

        {/* Drop zone */}
        <div
          className={`ux4g-file-upload
            ${isDragging ? "ux4g-file-upload-dragging" : ""}
            ${displayError ? "ux4g-file-upload-error" : ""}
            ${disabled ? "ux4g-file-upload-disabled" : ""}
          `}
          onDragEnter={handleDragEnter}
          onDragOver={handleDragOver}
          onDragLeave={handleDragLeave}
          onDrop={handleDrop}
        >
          {/* Upload icon */}
          <span
            className="material-symbols-outlined ux4g-text-primary ux4g-fs-32"
            aria-hidden="true"
          >
            cloud_upload
          </span>

          <div className="ux4g-fs-16 ux4g-fw-bold ux4g-neutral-primary">
            Drop all brief related files here
          </div>

          <div className="ux4g-fs-14 ux4g-neutral-secondary ux4g-fw-regular">
            {acceptedFileTypes} · Max {maxSizeMB} MB per file
          </div>

          <div className="ux4g-fs-14 ux4g-neutral-secondary ux4g-fw-regular">Or</div>

          {/* ACTION BUTTONS */}
          <div className="ux4g-file-upload-actions">
            {/* Upload */}
            <button
              type="button"
              className="ux4g-btn ux4g-btn-outline-primary ux4g-btn-md"
              onClick={handleBrowse}
              disabled={disabled}
            >
              <span
                className="material-symbols-outlined ux4g-text-primary ux4g-fs-20"
                aria-hidden="true"
              >
                cloud_upload
              </span>
              Upload
            </button>

            {/* Submit */}
            {files.length > 0 && (
              <button
                type="button"
                className="ux4g-btn ux4g-btn-primary ux4g-btn-md"
                onClick={handleSubmit}
                disabled={
                  disabled ||
                  files.every(
                    (item) =>
                      item.status === "uploaded" || item.status === "uploading",
                  )
                }
              >
                <span
                  className="material-symbols-outlined ux4g-fs-20"
                  aria-hidden="true"
                >
                  check
                </span>
                Submit
              </button>
            )}
          </div>
        </div>

        {helperText && !displayError && (
          <p className="ux4g-fs-12">{helperText}</p>
        )}

        {displayError && (
          <div className="ux4g-input-helper">
            <span
              className="ux4g-icon-outlined ux4g-input-helper-icon"
              aria-hidden="true"
            >
              error
            </span>

            <span className="ux4g-input-helper-text ux4g-fs-12">
              {displayError}
            </span>
          </div>
        )}
      </div>

      {/* FILE LIST */}
      {files.length > 0 && (
        <div className="ux4g-file-upload-files">
          {files.map((fileItem) => {
            const { file } = fileItem;

            return (
              <div
                key={fileItem.id}
                className={`ux4g-file-upload-file ux4g-border ${
                  fileItem.status === "error" ? "ux4g-border-error-strong" : ""
                }`}
              >
                {/* FILE INFORMATION */}
                <div className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-s">
                  {/* Document icon */}
                  <span
                    className="material-symbols-outlined ux4g-fs-24 ux4g-file-upload-document-icon"
                    aria-hidden="true"
                  >
                    description
                  </span>

                  <div
                    className={`ux4g-d-flex ux4g-flex-col ${
                      fileItem.status === "error"
                        ? "ux4g-text-error"
                        : "ux4g-text-success"
                    }`}
                  >
                    <span className="ux4g-fs-14 ux4g-fw-semibold">
                      {file.name}
                    </span>

                    <span className="ux4g-fs-12 ux4g-text-neutral">
                      {formatFileSize(file.size)}
                    </span>
                  </div>
                </div>

                {/* STATUS + REMOVE */}
                <div className="ux4g-d-flex ux4g-ai-center ux4g-inline-gap-s">
                  {renderFileStatus(fileItem)}

                  <button
                    type="button"
                    className="ux4g-btn ux4g-btn-text-neutral-primary ux4g-btn-sm ux4g-file-upload-remove"
                    onClick={() => handleRemove(fileItem.id)}
                    disabled={disabled}
                    aria-label={`Remove ${file.name}`}
                  >
                    <span
                      className="material-symbols-outlined ux4g-fs-20"
                      aria-hidden="true"
                    >
                      close
                    </span>
                  </button>
                </div>
              </div>
            );
          })}
          {files.some((item) => item.status === "error") && (
            <>
              <div className="ux4g-text-error ux4g-fs-12 ux4g-file-upload-list-error">
                Unable to upload documents.
              </div>
            </>
          )}
        </div>
      )}
    </div>
  );
}

export default FileUpload;

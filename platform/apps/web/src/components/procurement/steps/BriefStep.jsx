import React, { useRef, useState } from "react";
import FileUpload from "../../common/FileUpload";
import FormField from "../../common/FormField";
import SelectField from "../../common/SelectField";
import Title from "../Title";
import GuidanceCard from "../GuidanceCard";

const BriefStep = ({ data, updateForm, errors }) => {
  const fileInputRef = useRef(null);
  const [briefFiles, setBriefFiles] = useState([]);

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

  const formatFileSize = (bytes) => {
    if (bytes < 1024) {
      return `${bytes} B`;
    }
    if (bytes < 1024 * 1024) {
      return `${(bytes / 1024).toFixed(1)} KB`;
    }
    return `${(bytes / (1024 * 1024)).toFixed(2)} MB`;
  };

  const handleFileInputChange = (event) => {
    const selectedFiles = Array.from(event.target.files || []);
    if (selectedFiles.length > 0) {
      addFiles(selectedFiles);
    }
  };

  const addFiles = (selectedFiles) => {
    if (!selectedFiles.length) {
      return;
    }

    setBriefFiles((previousFiles) => {
      const existingKeys = new Set(
        previousFiles.map((item) => getFileKey(item.file)),
      );

      const newFileItems = selectedFiles
        .filter((file) => !existingKeys.has(getFileKey(file)))
        .map((file) => ({
          id: `${getFileKey(file)}-${crypto.randomUUID()}`,
          file,
          status: "ready",
          error: "",
        }));

      const updatedFiles = [...previousFiles, ...newFileItems];

      // Update form data with the files
      updateForm({
        briefFiles: updatedFiles.map((item) => item.file),
      });

      return updatedFiles;
    });

    // Reset native input so the same file can be selected again
    if (fileInputRef.current) {
      fileInputRef.current.value = "";
    }
  };

  const handleUploadClick = () => {
    fileInputRef.current?.click();
  };

  const handleRemoveFile = (id) => {
    setBriefFiles((previousFiles) => {
      const updatedFiles = previousFiles.filter((item) => item.id !== id);

      // Update form data with remaining files
      updateForm({
        briefFiles: updatedFiles.map((item) => item.file),
      });

      return updatedFiles;
    });

    if (fileInputRef.current) {
      fileInputRef.current.value = "";
    }
  };

  return (
    <div className="ux4g-row">
      <section className="ux4g-col-8">
        <div className="ux4g-px-l">
          {/* Page Title  */}
          <Title heading="Step 1: Brief" subHeading="1 of 8 steps complete" />

          {/* Procurement Brief */}
          <div className="ux4g-mb-xl">
            <div className="ux4g-mb-xs ux4g-d-flex ux4g-ai-end ux4g-jc-between">
              <div>
                <label
                  className="ux4g-fs-16 ux4g-fw-semibold"
                  htmlFor="p-brief"
                >
                  Procurement Brief
                  <span className="ux4g-ml-2xs ux4g-text-error-default">*</span>
                </label>

                <p className="ux4g-mt-2xs ux4g-fs-12 ux4g-text-neutral-secondary">
                  Describe the full context, objectives, and background of this
                  procurement. You can type your brief, upload files, or do
                  both.
                </p>
              </div>
              {/* Type / Upload switch */}
              {/* <div
                className="ux4g-d-flex"
                role="group"
                aria-label="Brief input mode"
              >
                <button
                  type="button"
                  aria-pressed={data.briefMode === "type"}
                  onClick={() =>
                    updateForm({
                      briefMode: "type",
                    })
                  }
                  className={[
                    "ux4g-btn ux4g-btn-sm ux4g-radius-right-none",
                    data.briefMode === "type"
                      ? "ux4g-btn-primary"
                      : "ux4g-btn-text-neutral",
                  ].join(" ")}
                >
                  Type
                </button>

                <button
                  type="button"
                  aria-pressed={data.briefMode === "upload"}
                  onClick={() =>
                    updateForm({
                      briefMode: "upload",
                    })
                  }
                  className={[
                    "ux4g-btn ux4g-btn-sm ux4g-radius-left-none",
                    data.briefMode === "upload"
                      ? "ux4g-btn-primary"
                      : "ux4g-btn-text-neutral",
                  ].join(" ")}
                >
                  <span
                    className="material-symbols-outlined ux4g-fs-16"
                    aria-hidden="true"
                  >
                    file_upload
                  </span>
                  Upload
                </button>
              </div> */}
            </div>
            {/* TYPE MODE */}
            {/* {data.briefMode === "type" && ( */}
            <div>
              <div
                className={`ux4g-textarea-container ux4g-textarea-lg ${
                  errors.brief ? "ux4g-textarea-error" : "ux4g-textarea-default"
                }`}
              >
                <div className="ux4g-textarea ux4g-relative">
                  <textarea
                    id="p-brief"
                    className="ux4g-textarea-input ux4g-fs-12"
                    // maxLength="200"
                    value={data.brief}
                    onChange={(event) =>
                      updateForm({
                        brief: event.target.value,
                      })
                    }
                    placeholder="Write the procurement brief here — include context, background, expected outcomes, key deliverables, and any constraints or compliance requirements that bidders should be aware of..."
                    aria-invalid={Boolean(errors.brief)}
                    aria-describedby={
                      errors.brief ? "p-brief-error" : undefined
                    }
                    style={{
                      paddingBottom: "50px",
                    }}
                  ></textarea>
                  {/* <div className="ux4g-textarea-counter">
                      {data.brief?.length || 0} / 200
                    </div> */}
                  {/* {data.brief?.trim() && ( */}
                  {/* )} */}
                  <div
                    className="ux4g-absolute ux4g-bottom-0 ux4g-start-0 ux4g-end-0"
                    style={{
                      height: "40px",
                      backgroundColor: "#ffffff",
                      borderTop:
                        "1px solid var(--ux4g-border-neutral-subtle, #e5e5e5)",
                    }}
                  />
                  {/* Hidden file input */}
                  <input
                    ref={fileInputRef}
                    type="file"
                    hidden
                    multiple
                    accept=".pdf,.doc,.docx,.jpg,.png"
                    onChange={handleFileInputChange}
                  />

                  <button
                    type="button"
                    className="ux4g-btn-outline-neutral ux4g-btn-xs ux4g-absolute ux4g-bottom-0 ux4g-start-0 ux4g-m-xs text-submit-btn"
                    aria-label="Upload brief file"
                    onClick={handleUploadClick}
                    style={{ zIndex: 1 }}
                  >
                    <span
                      className="material-symbols-outlined ux4g-fs-14"
                      aria-hidden="true"
                    >
                      upload
                    </span>
                    Upload
                  </button>
                  {(data.brief?.trim() || briefFiles?.length > 0) && (
                    <button
                      type="button"
                      className="ux4g-btn-outline-primary ux4g-btn-xs ux4g-absolute ux4g-bottom-0 ux4g-end-0 ux4g-m-xs text-submit-btn"
                      aria-label="Submit brief"
                      style={{ zIndex: 1 }}
                    >
                      Submit
                    </button>
                  )}
                </div>
                {errors.brief && (
                  <div className="ux4g-textarea-helper" id="p-brief-error">
                    <span className="ux4g-icon-outlined ux4g-textarea-helper-icon">
                      error
                    </span>
                    <span className="ux4g-textarea-helper-text">
                      {errors.brief}
                    </span>
                  </div>
                )}
              </div>

              {/* FILE LIST */}
              {briefFiles.length > 0 && (
                <div className="ux4g-file-upload-files">
                  {briefFiles.map((fileItem) => {
                    const { file } = fileItem;

                    return (
                      <div
                        key={fileItem.id}
                        className={`ux4g-file-upload-file ux4g-border ${
                          fileItem.status === "error"
                            ? "ux4g-border-error-strong"
                            : ""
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

                        {/* REMOVE */}
                        <button
                          type="button"
                          className="ux4g-btn ux4g-btn-text-neutral-primary ux4g-btn-sm ux4g-file-upload-remove"
                          onClick={() => handleRemoveFile(fileItem.id)}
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
                    );
                  })}
                </div>
              )}
            </div>
            {/* )} */}
            {/* UPLOAD MODE */}
            {/* {data.briefMode === "upload" && (
              <FileUpload
                files={data.briefFiles}
                onChange={(files) =>
                  updateForm({
                    briefFiles: files,
                  })
                }
                error={errors.briefFiles}
              />
            )} */}
          </div>

          {/* Procurement Title */}
          <div className="ux4g-mb-xl">
            <div className="ux4g-row ux4g-gutter-xs">
              <div className="ux4g-col-12">
                <FormField
                  label="Procurement Title"
                  type="text"
                  required
                  hint="A concise, official title for this tender notice."
                  inputId="p-title"
                  value={data.title}
                  onChange={(value) => {
                    updateForm({
                      title: value,
                    });
                  }}
                  placeholder="Enter procurement title"
                  error={errors.title}
                />
              </div>
              <div className="ux4g-col-6 ux4g-col-sm-12">
                <SelectField
                  label="Ministry/ Department"
                  inputId="p-ministry"
                  value={data.ministry}
                  onChange={(value) =>
                    updateForm({
                      ministry: value,
                    })
                  }
                  placeholder="Select Ministry"
                  options={[
                    "Ministry of Health",
                    "Ministry of Finance",
                    "Ministry of Education",
                  ]}
                />
              </div>
              <div className="ux4g-col-6 ux4g-col-sm-12">
                <FormField
                  label="Estimated Value (₹ Crore)"
                  type="number"
                  required
                  inputId="p-estimation"
                  value={data.estimatedValue}
                  onChange={(value) => {
                    updateForm({
                      estimatedValue: value,
                    });
                  }}
                  placeholder="0.00"
                  error={errors.estimatedValue}
                >
                  <span className="ux4g-fs-12">Cr</span>
                </FormField>
              </div>
              <div className="ux4g-col-6 ux4g-col-sm-12">
                <SelectField
                  label="Sector"
                  inputId="p-sector"
                  required
                  value={data.sector}
                  onChange={(value) =>
                    updateForm({
                      sector: value,
                    })
                  }
                  placeholder="Select Sector"
                  options={[
                    "Healthcare",
                    "Education",
                    "Infrastructure",
                    "Technology",
                  ]}
                  error={errors.sector}
                />
              </div>
              <div className="ux4g-col-6 ux4g-col-sm-12">
                <SelectField
                  label="Procurement Platform"
                  required
                  inputId="p-platform"
                  value={data.platform}
                  onChange={(value) =>
                    updateForm({
                      platform: value,
                    })
                  }
                  placeholder="Select platform"
                  options={["GeM", "eProcure", "CPPP"]}
                  error={errors.platform}
                />
              </div>
              <div className="ux4g-col-6 ux4g-col-sm-12">
                <SelectField
                  label="Geographical Scope"
                  required
                  inputId="p-scope"
                  value={data.geographicalScope}
                  onChange={(value) =>
                    updateForm({
                      geographicalScope: value,
                    })
                  }
                  placeholder="Select Center/State"
                  options={[
                    "Central",
                    "Delhi",
                    "Maharashtra",
                    "Karnataka",
                    "Tamil Nadu",
                  ]}
                  error={errors.geographicalScope}
                />
              </div>
              <div className="ux4g-col-6 ux4g-col-sm-12">
                <SelectField
                  label="Category"
                  required
                  inputId="p-category"
                  value={data.category}
                  onChange={(value) =>
                    updateForm({
                      category: value,
                    })
                  }
                  placeholder="Select Category"
                  options={[
                    "Goods",
                    "Services",
                    "Works",
                    "Consulting Services",
                  ]}
                  error={errors.category}
                />
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* Guidance */}
      <aside className="ux4g-col-4">
        <GuidanceCard
          list={[
            "Be specific about deliverables and timelines",
            "Mention applicable compliance frameworks",
            "Indicate budget approval status",
          ]}
        />
      </aside>
    </div>
  );
};

export default BriefStep;

import ErrorNotice, { FieldError } from "./ErrorNotice.jsx";
import React, { useEffect, useRef, useState } from "react";
import {
  CheckCircle2,
  Clock3,
  ImagePlus,
  Loader2,
  Plus,
  Save,
  Upload,
  X,
} from "lucide-react";
import Modal from "./Modal.jsx";
import { api, ApiError, formatDate, formatTime } from "../lib.js";

const DEFAULT_CATEGORIES = [
  "Equipment",
  "Electronics",
  "Furniture",
  "Tools",
  "Vehicles",
  "Other",
];

export default function AssetForm({
  asset = null,
  categories,
  onClose,
  onSaved,
}) {
  const editing = asset !== null;
  const [assetId, setAssetId] = useState(asset?.assetId || "");
  const [category, setCategory] = useState(asset?.category || "");
  const [customCategory, setCustomCategory] = useState("");
  const [photo, setPhoto] = useState(null);
  const [preview, setPreview] = useState("");
  const [error, setError] = useState("");
  const [fields, setFields] = useState({});
  const formRef = useRef(null);
  const clearField = (name) =>
    setFields((current) => ({ ...current, [name]: undefined }));
  const [busy, setBusy] = useState(false);
  const [dragging, setDragging] = useState(false);
  const input = useRef(null);
  useEffect(() => {
    if (!photo) {
      setPreview(asset?.photoUrl || "");
      return;
    }
    const url = URL.createObjectURL(photo);
    setPreview(url);
    return () => URL.revokeObjectURL(url);
  }, [photo, asset?.photoUrl]);
  const choose = (file) => {
    if (!file) return;
    if (!["image/jpeg", "image/png", "image/webp"].includes(file.type)) {
      setError(
        new ApiError("Choose a JPG, PNG, or WebP photograph.", {
          code: "INVALID_PHOTO",
        }),
      );
      setFields((current) => ({
        ...current,
        photo: "Choose a JPG, PNG, or WebP photograph.",
      }));
      return;
    }
    if (file.size > 8 * 1024 * 1024) {
      setError(
        new ApiError("Photograph must be 8 MB or smaller.", {
          code: "PHOTO_TOO_LARGE",
        }),
      );
      setFields((current) => ({
        ...current,
        photo: "Photograph must be 8 MB or smaller.",
      }));
      return;
    }
    setError("");
    clearField("photo");
    setPhoto(file);
  };
  const submit = async (event) => {
    event.preventDefault();
    if (!photo && !editing) {
      setError(
        new ApiError("Add a photograph before saving this asset.", {
          code: "PHOTO_REQUIRED",
        }),
      );
      setFields({ photo: "Add a photograph before saving." });
      return;
    }
    const form = new FormData();
    form.append("assetId", assetId.trim());
    form.append(
      "category",
      category === "__custom" ? customCategory.trim() : category,
    );
    if (photo) form.append("photo", photo);
    setBusy(true);
    setError("");
    setFields({});
    try {
      const saved = await api(
        editing ? `/api/assets/${asset.id}` : "/api/assets",
        {
          method: editing ? "PUT" : "POST",
          body: form,
        },
      );
      onSaved(saved);
    } catch (err) {
      setError(err);
      setFields(err.fields || {});
      setBusy(false);
      requestAnimationFrame(() =>
        formRef.current?.querySelector('[aria-invalid="true"]')?.focus(),
      );
    }
  };
  return (
    <Modal
      title={editing ? "Edit asset" : "Register an asset"}
      subtitle={
        editing
          ? "Update the details or replace the photograph."
          : "Enter the asset details and upload a photograph."
      }
      onClose={onClose}
      busy={busy}
    >
      <form ref={formRef} onSubmit={submit} className="asset-form">
        <fieldset disabled={busy}>
          <div className="form-row">
            <label>
              Asset ID <span>*</span>
              <input
                id="asset-id"
                aria-invalid={Boolean(fields.assetId)}
                aria-describedby={fields.assetId ? "asset-id-error" : undefined}
                autoComplete="off"
                required
                maxLength={80}
                pattern={String.raw`[A-Za-z0-9][A-Za-z0-9 ._\/\-]*`}
                title="Start with a letter or number. Letters, numbers, spaces, dots, underscores, slashes, and dashes are allowed."
                placeholder="e.g. WH-0042"
                value={assetId}
                onChange={(e) => {
                  setAssetId(e.target.value);
                  clearField("assetId");
                }}
              />
              <FieldError id="asset-id-error" message={fields.assetId} />
              <small>The unique identification number on your asset.</small>
            </label>
            <label>
              Category <span>*</span>
              <select
                aria-invalid={
                  category !== "__custom" && Boolean(fields.category)
                }
                aria-describedby={
                  category !== "__custom" && fields.category
                    ? "category-error"
                    : undefined
                }
                required
                value={category}
                onChange={(e) => {
                  setCategory(e.target.value);
                  clearField("category");
                }}
              >
                <option value="" disabled>
                  Select a category
                </option>
                {[
                  ...new Set([
                    ...DEFAULT_CATEGORIES,
                    ...categories,
                    ...(asset ? [asset.category] : []),
                  ]),
                ]
                  .sort()
                  .map((c) => (
                    <option key={c}>{c}</option>
                  ))}
                <option value="__custom">Add a new category…</option>
              </select>
              {category !== "__custom" && (
                <FieldError id="category-error" message={fields.category} />
              )}
            </label>
          </div>
          {category === "__custom" && (
            <label className="custom-category">
              New category <span>*</span>
              <input
                required
                maxLength={60}
                aria-invalid={Boolean(fields.category)}
                aria-describedby={
                  fields.category ? "category-error" : undefined
                }
                placeholder="e.g. Safety equipment"
                value={customCategory}
                onChange={(e) => {
                  setCustomCategory(e.target.value);
                  clearField("category");
                }}
              />
              <FieldError id="category-error" message={fields.category} />
            </label>
          )}
          <label className="photo-label">
            Asset photograph {!editing && <span>*</span>}
          </label>
          <input
            className="sr-only"
            type="file"
            accept="image/jpeg,image/png,image/webp"
            ref={input}
            aria-label="Upload asset photograph"
            onChange={(e) => {
              choose(e.target.files[0]);
              e.target.value = "";
            }}
          />
          <button
            type="button"
            aria-invalid={Boolean(fields.photo)}
            aria-describedby={fields.photo ? "photo-error" : undefined}
            className={`upload-zone ${dragging ? "dragging" : ""} ${photo ? "has-photo" : ""}`}
            onClick={() => input.current.click()}
            onDragOver={(e) => {
              e.preventDefault();
              setDragging(true);
            }}
            onDragLeave={() => setDragging(false)}
            onDrop={(e) => {
              e.preventDefault();
              setDragging(false);
              choose(e.dataTransfer.files[0]);
            }}
          >
            {preview ? (
              <>
                <img
                  src={preview}
                  alt={
                    photo
                      ? "Selected asset preview"
                      : "Current asset photograph"
                  }
                />
                <span className="replace-photo">
                  <ImagePlus size={17} /> Change photograph
                </span>
              </>
            ) : (
              <>
                <span className="upload-icon">
                  <Upload size={25} />
                </span>
                <strong>Click to upload or drag and drop</strong>
                <span>JPG, PNG or WebP · up to 8 MB</span>
                <small>You can also choose a photo from your phone.</small>
              </>
            )}
          </button>
          <FieldError id="photo-error" message={fields.photo} />
          {photo && (
            <div className="file-info">
              <CheckCircle2 size={16} />
              <span>{photo.name}</span>
              <small>{(photo.size / 1024 / 1024).toFixed(2)} MB</small>
              <button
                type="button"
                className="icon-button"
                aria-label="Remove photograph"
                onClick={() => setPhoto(null)}
              >
                <X size={16} />
              </button>
            </div>
          )}
          {editing && !photo && (
            <small>
              Keep the current photograph, or upload a new image to replace it.
            </small>
          )}
          <div className="timestamp-note">
            <Clock3 size={18} />
            <div>
              <strong>
                {editing
                  ? "Original registration date"
                  : "Date and time are recorded automatically"}
              </strong>
              <p>
                {editing
                  ? `${formatDate(asset.createdAt)} at ${formatTime(asset.createdAt)}. Editing keeps this timestamp.`
                  : "The server timestamps your record when you save it."}
              </p>
            </div>
          </div>
        </fieldset>
        <ErrorNotice error={error} />
        <footer className="modal-footer">
          <button
            type="button"
            className="secondary-button"
            onClick={onClose}
            disabled={busy}
          >
            Cancel
          </button>
          <button className="primary-button" disabled={busy}>
            {busy ? (
              <Loader2 className="spin" size={17} />
            ) : editing ? (
              <Save size={17} />
            ) : (
              <Plus size={17} />
            )}
            {busy ? "Saving asset…" : editing ? "Save changes" : "Save asset"}
          </button>
        </footer>
      </form>
    </Modal>
  );
}

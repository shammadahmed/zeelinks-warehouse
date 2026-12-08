import React from "react";

export default function ErrorNotice({ error }) {
  if (!error) return null;
  return (
    <div className="error-message" role="alert">
      <p>{typeof error === "string" ? error : error.message}</p>
      {error.requestId && (
        <small className="error-reference">
          Request reference: {error.requestId}
        </small>
      )}
    </div>
  );
}

export function FieldError({ id, message }) {
  return message ? (
    <small className="field-error" id={id}>
      {message}
    </small>
  ) : null;
}

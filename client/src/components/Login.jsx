import ErrorNotice, { FieldError } from "./ErrorNotice.jsx";
import React, { useState } from "react";
import { api } from "../lib.js";

export default function Login({ onSignedIn, notice }) {
  const [username, setUsername] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");
  const [fields, setFields] = useState({});
  const [busy, setBusy] = useState(false);
  const submit = async (event) => {
    event.preventDefault();
    setBusy(true);
    setError("");
    setFields({});
    try {
      const session = await api("/api/auth/login", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ username: username.trim(), password }),
      });
      setPassword("");
      onSignedIn(session);
    } catch (err) {
      setError(err);
      setFields(err.fields || {});
    } finally {
      setBusy(false);
    }
  };
  return (
    <div className="login-page">
      <div className="login-card">
        <div className="brand">
          <img
            src="https://zeelinks.com.pk/assets/logo/logo.png"
            alt="Zee Links"
          />
          <span className="brand-text">
            <span className="brand-name">Zee links</span>
            <span className="brand-subtitle">Warehouse</span>
          </span>
        </div>
        <h1>Sign in</h1>
        <p>Use your warehouse operator account.</p>
        <form className="login-form" onSubmit={submit}>
          <label htmlFor="username">Username</label>
          <input
            id="username"
            aria-invalid={Boolean(fields.username)}
            aria-describedby={fields.username ? "username-error" : undefined}
            autoComplete="username"
            required
            maxLength={50}
            value={username}
            disabled={busy}
            onChange={(event) => {
              setUsername(event.target.value);
              setFields((current) => ({ ...current, username: undefined }));
            }}
          />
          <FieldError id="username-error" message={fields.username} />
          <label htmlFor="password">Password</label>
          <input
            id="password"
            aria-invalid={Boolean(fields.password)}
            aria-describedby={fields.password ? "password-error" : undefined}
            type="password"
            autoComplete="current-password"
            required
            maxLength={256}
            value={password}
            disabled={busy}
            onChange={(event) => {
              setPassword(event.target.value);
              setFields((current) => ({ ...current, password: undefined }));
            }}
          />
          <FieldError id="password-error" message={fields.password} />
          <ErrorNotice error={error || notice} />
          <button className="primary-button" disabled={busy}>
            {busy ? "Signing in…" : "Sign in"}
          </button>
        </form>
      </div>
    </div>
  );
}

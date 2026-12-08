const dateFormatter = new Intl.DateTimeFormat(undefined, {
  day: "2-digit",
  month: "short",
  year: "numeric",
});
const timeFormatter = new Intl.DateTimeFormat(undefined, {
  hour: "2-digit",
  minute: "2-digit",
});
export const timezone = Intl.DateTimeFormat().resolvedOptions().timeZone;
export const formatDate = (date) => dateFormatter.format(new Date(date));
export const formatTime = (date) => timeFormatter.format(new Date(date));

let csrfToken = "";
export function setSession(session) {
  csrfToken = session?.csrfToken || "";
}

export class ApiError extends Error {
  constructor(
    message,
    {
      status = 0,
      code = "CLIENT_ERROR",
      fields = {},
      requestId = null,
      retryAfter = null,
    } = {},
  ) {
    super(message);
    this.name = "ApiError";
    this.status = status;
    this.code = code;
    this.fields = fields;
    this.requestId = requestId;
    this.retryAfter = retryAfter;
  }
}

export async function api(url, options = {}) {
  const headers = new Headers(options.headers);
  if (
    options.method &&
    !["GET", "HEAD"].includes(options.method.toUpperCase())
  ) {
    headers.set("X-Warehouse-Request", "true");
    if (csrfToken) headers.set("X-CSRF-Token", csrfToken);
  }
  let response;
  try {
    response = await fetch(url, {
      ...options,
      headers,
      credentials: "same-origin",
    });
  } catch (error) {
    if (error.name === "AbortError") throw error;
    throw new ApiError(
      "Check your network connection and make sure the server is running, then try again.",
      { code: "NETWORK_ERROR" },
    );
  }
  if (response.status === 204 && response.ok) return null;
  let data;
  try {
    data = await response.json();
  } catch {
    throw new ApiError(
      "The server returned an unexpected response. Please try again.",
      {
        status: response.status,
        code: "INVALID_RESPONSE",
        requestId: response.headers.get("X-Request-ID"),
      },
    );
  }
  if (!response.ok) {
    const body = data?.error;
    const error = new ApiError(
      typeof body?.message === "string"
        ? body.message
        : "The request failed. Please try again.",
      {
        status: response.status,
        code: typeof body?.code === "string" ? body.code : "HTTP_ERROR",
        fields:
          body?.fields &&
          typeof body.fields === "object" &&
          !Array.isArray(body.fields)
            ? body.fields
            : {},
        requestId:
          typeof body?.requestId === "string"
            ? body.requestId
            : response.headers.get("X-Request-ID"),
        retryAfter: response.headers.has("Retry-After")
          ? Number(response.headers.get("Retry-After"))
          : null,
      },
    );
    if (response.status === 401 && url !== "/api/auth/login") {
      window.dispatchEvent(
        new CustomEvent("session-expired", { detail: error }),
      );
    }
    throw error;
  }
  return data;
}

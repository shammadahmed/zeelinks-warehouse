/** Run the real React → FastAPI → SQLite flow in an isolated temporary store. */
import { chromium, expect } from "@playwright/test";
import { spawn, execFileSync } from "node:child_process";
import { existsSync } from "node:fs";
import { mkdtemp, readFile, mkdir, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";

const root = fileURLToPath(new URL("../", import.meta.url));
const dataDir = await mkdtemp(path.join(tmpdir(), "zeelinks-browser-"));
const output = path.join(root, "docs/screenshots");
const port = Number(process.env.ZEELINKS_BROWSER_PORT || 3101);
const baseURL = `http://127.0.0.1:${port}`;
const localPython = path.join(
  root,
  ".venv",
  process.platform === "win32" ? "Scripts/python.exe" : "bin/python",
);
const python =
  process.env.ZEELINKS_PYTHON ||
  (existsSync(localPython) ? localPython : "python");
// An isolated test-only account; real accounts are created with server.manage.
const username = "browser-operator";
const password = "browser-test-password";
execFileSync(
  python,
  [
    "-c",
    "from pathlib import Path; from server.database import initialize; from server.auth import save_user; import os; p=Path(os.environ['DATA_DIR']); initialize(p); save_user(p, 'browser-operator', 'browser-test-password')",
  ],
  { cwd: root, env: { ...process.env, DATA_DIR: dataDir } },
);
let apiCookie;
let csrfToken;
async function authenticatedFetch(url, options = {}) {
  return fetch(url, {
    ...options,
    headers: {
      ...options.headers,
      Cookie: apiCookie,
      "X-CSRF-Token": csrfToken,
    },
  });
}
let browser;
let logs = "";
let spawnError;
const server = spawn(
  python,
  [
    "-m",
    "uvicorn",
    "server.app:app",
    "--host",
    "127.0.0.1",
    "--port",
    String(port),
  ],
  {
    cwd: root,
    env: { ...process.env, DATA_DIR: dataDir },
    stdio: ["ignore", "pipe", "pipe"],
  },
);
server.stdout.on("data", (chunk) => {
  logs += chunk;
});
server.stderr.on("data", (chunk) => {
  logs += chunk;
});
server.on("error", (error) => {
  spawnError = error;
});

async function waitForServer() {
  const deadline = Date.now() + 30_000;
  while (Date.now() < deadline) {
    if (spawnError) throw spawnError;
    if (server.exitCode !== null)
      throw new Error(`FastAPI exited before startup.\n${logs}`);
    try {
      const response = await fetch(`${baseURL}/api/health`, {
        signal: AbortSignal.timeout(1000),
      });
      if (response.ok) return;
    } catch {
      /* Startup is still in progress. */
    }
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  throw new Error(`FastAPI did not start within 30 seconds.\n${logs}`);
}

try {
  await waitForServer();
  const login = await fetch(`${baseURL}/api/auth/login`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "X-Warehouse-Request": "true",
    },
    body: JSON.stringify({ username, password }),
  });
  if (!login.ok) throw new Error("API login failed");
  apiCookie = login.headers.get("set-cookie").split(";")[0];
  csrfToken = (await login.json()).csrfToken;
  for (const [id, category, image] of [
    ["DEMO-WH-001", "Equipment", "crate"],
    ["DEMO-WH-002", "Electronics", "laptop"],
    ["DEMO-WH-003", "Tools", "tools"],
    ["DEMO-WH-004", "Furniture", "chair"],
    ["DEMO-WH-005", "Electronics", "camera"],
    ["DEMO-WH-006", "Tools", "drill"],
  ]) {
    const form = new FormData();
    form.append("assetId", id);
    form.append("category", category);
    form.append(
      "photo",
      new Blob([await readFile(path.join(root, `docs/demo/${image}.jpg`))], {
        type: "image/jpeg",
      }),
      `${image}.jpg`,
    );
    const response = await authenticatedFetch(`${baseURL}/api/assets`, {
      method: "POST",
      body: form,
    });
    if (response.status !== 201)
      throw new Error(`Demo seed failed: ${await response.text()}`);
  }

  browser = await chromium.launch({
    channel: process.env.ZEELINKS_BROWSER_CHANNEL || undefined,
  });
  const page = await browser.newPage({
    viewport: { width: 1440, height: 1060 },
    deviceScaleFactor: 1,
  });
  const errors = [];
  page.on("pageerror", (error) => errors.push(error.message));
  await page.goto(baseURL);
  await expect(
    page.getByRole("heading", { name: "Sign in", exact: true }),
  ).toBeVisible();
  await page.getByLabel("Username", { exact: true }).fill(username);
  await page.getByLabel("Password", { exact: true }).fill("wrong-password");
  await page.getByRole("button", { name: "Sign in", exact: true }).click();
  await expect(page.getByRole("alert")).toContainText(
    "Incorrect username or password",
  );
  await page.getByLabel("Password", { exact: true }).fill(password);
  await page.getByRole("button", { name: "Sign in", exact: true }).click();
  await expect(page.locator(".asset-card")).toHaveCount(6);
  await page.reload();
  await expect(page.locator(".brand-subtitle")).toHaveText("Warehouse");
  await expect(page.locator(".asset-card")).toHaveCount(6);
  await page.evaluate(() => document.fonts.ready);
  await expect
    .poll(() =>
      page
        .locator(".card-photo img")
        .evaluateAll((images) =>
          images.every((image) => image.complete && image.naturalWidth > 0),
        ),
    )
    .toBe(true);
  await mkdir(output, { recursive: true });
  await page.screenshot({
    path: path.join(output, "dashboard-desktop.png"),
    fullPage: true,
  });

  const search = page.getByRole("textbox", { name: "Search by Asset ID" });
  await search.fill("wh-002");
  await expect(page.locator(".asset-card")).toHaveCount(1);
  await page
    .getByRole("button", { name: "View DEMO-WH-002", exact: true })
    .click();
  await expect(page.getByRole("dialog")).toBeVisible();
  await expect(
    page.getByRole("dialog").getByText("Manual entry"),
  ).toBeVisible();
  await expect
    .poll(() =>
      page
        .locator(".detail-photo img")
        .evaluate((image) => image.complete && image.naturalWidth > 0),
    )
    .toBe(true);
  await page.screenshot({ path: path.join(output, "asset-detail.png") });
  await page.keyboard.press("Escape");
  await expect(page.getByRole("dialog")).toHaveCount(0);
  await search.fill("does-not-exist");
  await expect(
    page.getByRole("heading", { name: "No matching assets" }),
  ).toBeVisible();
  await page
    .getByRole("button", { name: "Clear filters", exact: true })
    .last()
    .click();
  await expect(page.locator(".asset-card")).toHaveCount(6);

  await page.getByRole("button", { name: "Add asset", exact: true }).click();
  let dialog = page.getByRole("dialog");
  await dialog.getByLabel(/Asset ID/).fill("DEMO-UI-007");
  await dialog.locator("select").selectOption("__custom");
  await dialog.getByLabel(/New category/).fill("Safety equipment");
  await dialog
    .getByLabel("Upload asset photograph")
    .setInputFiles(path.join(root, "docs/demo/drill.jpg"));
  await expect(dialog.getByAltText("Selected asset preview")).toBeVisible();
  await page.screenshot({ path: path.join(output, "register-form.png") });
  await dialog.getByRole("button", { name: "Save asset", exact: true }).click();
  await expect(page.getByRole("status")).toContainText(
    "DEMO-UI-007 has been registered.",
  );
  await expect(page.locator(".asset-card")).toHaveCount(7);

  // A duplicate remains in the form with an actionable error; no second row is created.
  await page.getByRole("button", { name: "Add asset", exact: true }).click();
  dialog = page.getByRole("dialog");
  await dialog.getByLabel(/Asset ID/).fill("demo-ui-007");
  await dialog.locator("select").selectOption("Tools");
  await dialog
    .getByLabel("Upload asset photograph")
    .setInputFiles(path.join(root, "docs/demo/tools.jpg"));
  await dialog.getByRole("button", { name: "Save asset", exact: true }).click();
  await expect(dialog.getByRole("alert")).toContainText(
    "An asset with this ID already exists.",
  );
  await expect(dialog.getByLabel(/Asset ID/)).toHaveValue("demo-ui-007");
  await expect(dialog.getByLabel(/Asset ID/)).toHaveAttribute(
    "aria-invalid",
    "true",
  );
  await expect(dialog.locator("#asset-id-error")).toHaveText(
    "Choose a unique Asset ID.",
  );
  await expect(dialog.getByRole("alert")).toContainText("Request reference:");
  await dialog.getByLabel(/Asset ID/).fill("NEW-ID");
  await expect(dialog.getByLabel(/Asset ID/)).toHaveAttribute(
    "aria-invalid",
    "false",
  );
  await dialog.getByRole("button", { name: "Cancel", exact: true }).click();

  // Edit details without requiring a new image, then replace the photograph.
  const originalResponse = await authenticatedFetch(
    `${baseURL}/api/assets?q=DEMO-UI-007`,
  );
  const original = (await originalResponse.json()).items[0];
  await page
    .getByRole("button", { name: "View DEMO-UI-007", exact: true })
    .click();
  await page
    .getByRole("dialog")
    .getByRole("button", { name: "Edit", exact: true })
    .click();
  dialog = page.getByRole("dialog");
  await expect(dialog.getByLabel(/Asset ID/)).toHaveValue("DEMO-UI-007");
  await dialog.getByLabel(/Asset ID/).fill("DEMO-EDITED-007");
  await dialog.locator("select").selectOption("Tools");
  await dialog
    .getByRole("button", { name: "Save changes", exact: true })
    .click();
  await expect(page.getByRole("status")).toContainText(
    "DEMO-EDITED-007 has been updated.",
  );
  await expect(
    page
      .getByRole("dialog")
      .getByRole("heading", { name: "DEMO-EDITED-007", exact: true }),
  ).toBeVisible();
  const detailUrl = `${baseURL}/api/assets/${original.id}`;
  let updated = await (await authenticatedFetch(detailUrl)).json();
  expect(updated.createdAt).toBe(original.createdAt);
  expect(updated.photoUrl).toBe(original.photoUrl);
  expect(updated.category).toBe("Tools");

  await page
    .getByRole("dialog")
    .getByRole("button", { name: "Edit", exact: true })
    .click();
  dialog = page.getByRole("dialog");
  await dialog
    .getByLabel("Upload asset photograph")
    .setInputFiles(path.join(root, "docs/demo/camera.jpg"));
  await dialog
    .getByRole("button", { name: "Save changes", exact: true })
    .click();
  await expect(
    page
      .getByRole("dialog")
      .getByRole("heading", { name: "DEMO-EDITED-007", exact: true }),
  ).toBeVisible();
  updated = await (await authenticatedFetch(detailUrl)).json();
  expect(updated.photoUrl).not.toBe(original.photoUrl);
  expect(updated.createdAt).toBe(original.createdAt);
  expect(
    (await authenticatedFetch(`${baseURL}${original.photoUrl}`)).status,
  ).toBe(404);

  // Opening, cancelling, or dismissing confirmation must not send DELETE.
  let deleteRequests = 0;
  page.on("request", (request) => {
    if (request.method() === "DELETE") deleteRequests += 1;
  });
  await page
    .getByRole("dialog")
    .getByRole("button", { name: "Delete", exact: true })
    .click();
  dialog = page.getByRole("dialog");
  await expect(
    dialog.getByRole("heading", { name: "Delete asset?", exact: true }),
  ).toBeVisible();
  await expect(
    dialog.getByText("DEMO-EDITED-007", { exact: true }),
  ).toBeVisible();
  await expect(
    dialog.getByRole("button", { name: "Cancel", exact: true }),
  ).toBeFocused();
  expect(deleteRequests).toBe(0);
  await dialog.getByRole("button", { name: "Cancel", exact: true }).click();
  await expect(
    page
      .getByRole("dialog")
      .getByRole("heading", { name: "DEMO-EDITED-007", exact: true }),
  ).toBeVisible();
  expect(deleteRequests).toBe(0);
  expect((await authenticatedFetch(detailUrl)).status).toBe(200);
  await page
    .getByRole("dialog")
    .getByRole("button", { name: "Delete", exact: true })
    .click();
  await expect(
    page.getByRole("heading", { name: "Delete asset?", exact: true }),
  ).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(
    page
      .getByRole("dialog")
      .getByRole("heading", { name: "DEMO-EDITED-007", exact: true }),
  ).toBeVisible();
  expect(deleteRequests).toBe(0);

  // A failed deletion remains in the dialog and can be retried successfully.
  await page.route(detailUrl, (route) => {
    if (route.request().method() === "DELETE")
      return route.fulfill({
        status: 500,
        contentType: "application/json",
        body: JSON.stringify({
          error: {
            code: "ASSET_DELETE_FAILED",
            message: "Could not delete the asset. Please try again.",
            fields: {},
            requestId: "browser-delete-reference",
          },
        }),
      });
    return route.continue();
  });
  await page
    .getByRole("dialog")
    .getByRole("button", { name: "Delete", exact: true })
    .click();
  await page
    .getByRole("dialog")
    .getByRole("button", { name: "Delete asset", exact: true })
    .click();
  await expect(page.getByRole("dialog").getByRole("alert")).toContainText(
    "Could not delete the asset.",
  );
  await expect(page.getByRole("dialog").getByRole("alert")).toContainText(
    "browser-delete-reference",
  );
  expect((await authenticatedFetch(detailUrl)).status).toBe(200);
  await page.unroute(detailUrl);
  await page
    .getByRole("dialog")
    .getByRole("button", { name: "Delete asset", exact: true })
    .click();
  await expect(page.getByRole("dialog")).toHaveCount(0);
  await expect(page.getByRole("status")).toContainText(
    "DEMO-EDITED-007 has been deleted.",
  );
  expect(deleteRequests).toBe(2);
  expect((await authenticatedFetch(detailUrl)).status).toBe(404);
  expect(
    (await authenticatedFetch(`${baseURL}${updated.photoUrl}`)).status,
  ).toBe(404);
  await expect(page.locator(".asset-card")).toHaveCount(6);

  await page.getByRole("button", { name: "List view" }).click();
  await expect(page.locator("tbody tr")).toHaveCount(6);
  await page.getByRole("button", { name: "Grid view" }).click();
  await page
    .getByRole("combobox", { name: "Filter by category" })
    .selectOption("Electronics");
  await expect(page.locator(".asset-card")).toHaveCount(2);
  await page
    .getByRole("combobox", { name: "Filter by category" })
    .selectOption("");
  await expect(page.locator(".asset-card")).toHaveCount(6);

  const listPattern = "**/api/assets?*";
  await page.route(listPattern, (route) => route.abort("failed"));
  await search.fill("network-check");
  await expect(page.getByRole("alert")).toContainText(
    "Check your network connection",
  );
  await page.unroute(listPattern);
  await page.getByRole("button", { name: "Try again", exact: true }).click();
  await expect(
    page.getByRole("heading", { name: "No matching assets" }),
  ).toBeVisible();
  await search.fill("");
  await expect(page.locator(".asset-card")).toHaveCount(6);

  await page.setViewportSize({ width: 390, height: 844 });
  await expect(
    page.getByRole("button", { name: "Add asset", exact: true }),
  ).toBeVisible();
  const overflow = await page.evaluate(
    () => document.documentElement.scrollWidth > window.innerWidth,
  );
  if (overflow) throw new Error("The mobile dashboard overflows horizontally.");
  await page.screenshot({
    path: path.join(output, "dashboard-mobile.png"),
    fullPage: true,
  });
  await page.getByRole("button", { name: "Add asset", exact: true }).click();
  await expect(page.getByRole("dialog")).toBeVisible();
  await page.keyboard.press("Escape");
  await page.route("**/api/assets?*", async (route) => {
    const response = await route.fetch();
    const body = await response.json();
    body.items[0].createdAt = "invalid-date";
    await route.fulfill({ response, json: body });
  });
  await page.reload();
  await expect(
    page.getByRole("heading", { name: "We couldn’t display the warehouse" }),
  ).toBeVisible();
  await page.unroute("**/api/assets?*");
  await page.getByRole("button", { name: "Reload page", exact: true }).click();
  await expect(page.locator(".asset-card")).toHaveCount(6);

  await page
    .getByRole("button", { name: `Sign out ${username}`, exact: true })
    .click();
  await expect(
    page.getByRole("heading", { name: "Sign in", exact: true }),
  ).toBeVisible();
  await expect(page.locator(".asset-card")).toHaveCount(0);
  expect(
    await page.evaluate(async () => (await fetch("/api/assets")).status),
  ).toBe(401);
  if (errors.length) throw new Error(`Browser errors: ${errors.join("; ")}`);
  console.log(`Browser workflow passed. Four screenshots saved to ${output}`);
} finally {
  await browser?.close();
  if (server.exitCode === null && !spawnError) {
    server.kill();
    await Promise.race([
      new Promise((resolve) => server.once("exit", resolve)),
      new Promise((resolve) =>
        setTimeout(() => {
          server.kill("SIGKILL");
          resolve();
        }, 3000),
      ),
    ]);
  }
  await rm(dataDir, { recursive: true, force: true });
}

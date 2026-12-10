import { useEffect, useState } from "react";
import { FileCog, RefreshCw } from "lucide-react";
import { lambek, openPath } from "../lambek.js";
import { t } from "../i18n.js";
import Servers, { preloadServers } from "./Servers.jsx";

const RISK_TONES = { low: "", medium: "warn", high: "danger" };
const STATUS_TEXT = {
  Connected: "running",
  Ready: "ready, starts on first use",
  Failed: "failed",
  Disabled: "disabled",
};
const EXAMPLE = `{
  "mcpServers": {
    "filesystem": {
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-filesystem", "C:\\\\Users\\\\you\\\\Desktop"]
    }
  }
}`;

// What the MCP part last showed, kept while the page is closed (as for the servers)
let last = null;

// Read once when the engine is ready: the servers and the MCP config, so the page opens with them
export function preloadConnectors() {
  return Promise.all([
    preloadServers(),
    lambek("mcp")
      .then((result) => (last = result))
      .catch(() => {}),
  ]);
}

// What Lambek can reach besides this machine: servers it acts on, and MCP servers whose tools become actions it can
// plan, simulate, and run
export default function Tools({ onChanged }) {
  const [data, setData] = useState(last);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);

  // Only Reload shows that it works; opening the page reads again without a sign
  async function load(params = {}, quiet = false) {
    if (!quiet) setBusy(true);
    setError(null);
    try {
      last = await lambek("mcp", params);
      setData(last);
      if (params.refresh) onChanged();
    } catch (problem) {
      setError(String(problem));
    } finally {
      if (!quiet) setBusy(false);
    }
  }

  useEffect(() => {
    load({}, true);
  }, []);

  async function openConfig() {
    const result = await lambek("mcp", { create: true });
    last = result;
    setData(result);
    await openPath(result.config);
  }

  return (
    <section className="tools">
      <div className="tools-inner">
        <h1>{t("Connectors")}</h1>
        <p className="lede">{t("What Lambek can reach besides this machine.")}</p>

        <Servers />

        <section className="connector-section">
          <div className="section-head">
            <h2>{t("MCP tools")}</h2>
            <p className="lede">
              {t("Local MCP servers. Each tool is checked like any other action.")}
            </p>
          </div>

          <div className="tools-bar">
            <span className="path" title={data?.config}>
              {data?.config}
            </span>
            <button className="button ghost" onClick={openConfig}>
              <FileCog size={14} /> {t("Open config")}
            </button>
            <button className="button" onClick={() => load({ refresh: true })} disabled={busy}>
              <RefreshCw size={14} className={busy ? "spin" : ""} /> {t("Reload")}
            </button>
          </div>

          {error && <p className="error">{error}</p>}

          {data && data.servers.length === 0 && (
            <div className="empty-state">
              {t("No servers yet. Add them to the config in the format below, then reload:")}
              <pre className="code">{EXAMPLE}</pre>
            </div>
          )}

          {data?.servers.map((server) => (
            <article key={server.name} className="server">
              <div className="server-head">
                <h2>{server.name}</h2>
                <span className={`tag ${server.status === "Failed" ? "danger" : ""}`}>
                  {STATUS_TEXT[server.status] ?? server.status}
                </span>
                {server.version && <span className="status-time">MCP {server.version}</span>}
              </div>
              {server.error && <p className="error">{server.error}</p>}
              {server.tools.map((tool) => (
                <div key={tool.action} className="tool">
                  <code>{tool.name}</code>
                  <span title={tool.description}>{tool.description || tool.title}</span>
                  <span className={`tag ${RISK_TONES[tool.risk]}`}>{tool.risk}</span>
                </div>
              ))}
              {server.skipped.length > 0 && (
                <p className="skipped">
                  {t("Not available:")}{" "}
                  {server.skipped.map((item) => `${item.tool} (${item.reason})`).join(", ")}
                </p>
              )}
            </article>
          ))}
        </section>
      </div>
    </section>
  );
}

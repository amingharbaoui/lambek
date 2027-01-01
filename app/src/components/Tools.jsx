import { useEffect, useState } from "react";
import { FileCog, Package, Plug, RefreshCw, Server } from "lucide-react";
import { lambek, openPath } from "../lambek.js";
import { t } from "../i18n.js";
import Guide from "./Guide.jsx";
import Packs, { preloadPacks } from "./Packs.jsx";
import Pages from "./Pages.jsx";
import Servers, { preloadServers } from "./Servers.jsx";

// (a server that works shows its tools, and nothing else to say)
const STATUS_TEXT = { Failed: "Failed", Disabled: "Disabled" };

// Two MCP servers to start from, one run by Node.js and one by Python (each is downloaded on its first use)
const SERVERS = [
  { title: "Node.js server", needs: "Node.js", name: "filesystem", command: "npx", args: ["-y", "@modelcontextprotocol/server-filesystem", "C:\\\\Users\\\\you\\\\Desktop"] },
  { title: "Python server", needs: "uv", name: "time", command: "uvx", args: ["mcp-server-time"] },
];

// What to put in the file: all of it when it holds no server yet, one more server otherwise
function configOf({ name, command, args }, first) {
  const entry = `"${name}": {\n  "command": "${command}",\n  "args": [${args.map((arg) => `"${arg}"`).join(", ")}]\n}`;
  return first ? `{\n  "mcpServers": {\n${entry.replace(/^/gm, "    ")}\n  }\n}` : entry;
}

// What the MCP part last showed, kept while the page is closed (as for the servers)
let last = null;

// Read once when the engine is ready: the servers and the MCP config, so the page opens with them
export function preloadConnectors() {
  return Promise.all([
    preloadPacks(),
    preloadServers(),
    lambek("mcp")
      .then((result) => (last = result))
      .catch(() => {}),
  ]);
}

const PAGES = {
  packs: { label: "Packs", icon: Package, about: "Each pack adds things Lambek can do." },
  servers: { label: "Servers", icon: Server, about: "Other computers Lambek can work on." },
  mcp: { label: "MCP tools", icon: Plug, about: "Programs that give Lambek more tools." },
};

const SHOWN = {
  packs: ({ categories, onChanged }) => <Packs categories={categories} onChanged={onChanged} />,
  servers: () => <Servers />,
  mcp: ({ onChanged }) => <Tools onChanged={onChanged} />,
};

// What Lambek works with: its packs, the servers it acts on, and MCP servers whose tools become actions it can plan,
// simulate, and run
export default function Connectors({ categories, onChanged, onClose }) {
  return (
    <Pages title={t("Connectors")} pages={PAGES} onClose={onClose}>
      {(page) => SHOWN[page]({ categories, onChanged })}
    </Pages>
  );
}

function Tools({ onChanged }) {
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
    <>
      <div className="settings-card">
        <div className="setting-row file-row">
          <div className="server-what">
            <b>{t("File")}</b>
            <span className="path" title={data?.config}>
              {data?.config}
            </span>
          </div>
          <button className="button" onClick={openConfig}>
            <FileCog size={14} /> {t("Open file")}
          </button>
          <button className="button" onClick={() => load({ refresh: true })} disabled={busy}>
            <RefreshCw size={14} className={busy ? "spin" : ""} /> {t("Reload")}
          </button>
        </div>

        {error && (
          <div className="setting-row">
            <p className="error">{error}</p>
          </div>
        )}

        {data && data.servers.length === 0 && (
          <div className="setting-row settings-none">{t("No MCP server yet.")}</div>
        )}

        {/* One row a server, its tools under it: what each does, and whether it asks before it runs */}
        {data?.servers.map((server) => (
          <div key={server.name} className="setting-row server-row">
            <Plug size={18} aria-hidden="true" />
            <div className="server-what">
              <b>{server.name}</b>
              {server.tools.length > 0 && <span>{t(server.tools.length === 1 ? "{0} tool" : "{0} tools", server.tools.length)}</span>}
            </div>
            {STATUS_TEXT[server.status] && <span className="server-state">{t(STATUS_TEXT[server.status])}</span>}
            {server.error && <p className="server-note error">{server.error}</p>}
            {server.tools.length > 0 && (
              <ul className="server-tools">
                {server.tools.map((tool) => (
                  <li key={tool.action}>
                    <code>{tool.name}</code>
                    <span title={tool.description}>{tool.description || tool.title}</span>
                    {tool.risk !== "low" && <small>{t("asks first")}</small>}
                  </li>
                ))}
              </ul>
            )}
            {server.skipped.length > 0 && (
              <p className="server-note">
                {t("Not available:")} {server.skipped.map((item) => `${item.tool} (${item.reason})`).join(", ")}
              </p>
            )}
          </div>
        ))}
      </div>

      {data && (
        <>
          <h4 className="settings-title">{t("Add an MCP server")}</h4>
          <div className="settings-card">
            {SERVERS.map((server) => (
              <Guide
                key={server.name}
                icon={Plug}
                title={t(server.title)}
                steps={[
                  [t("Install {0} if this computer does not have it.", server.needs)],
                  [t(data.servers.length === 0 ? "Open the file and replace its content with this, with your values:" : "Open the file and add this in mcpServers, with your values:"), configOf(server, data.servers.length === 0)],
                  [t("Save, then reload. The server appears above with its tools.")],
                ]}
              />
            ))}
          </div>
        </>
      )}
    </>
  );
}

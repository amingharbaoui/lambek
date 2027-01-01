import { useEffect, useState } from "react";
import { FileCog, Monitor, RefreshCw, SquareTerminal } from "lucide-react";
import { lambek, openPath } from "../lambek.js";
import { t } from "../i18n.js";
import { load, save } from "../storage.js";
import AddServer, { installCommand } from "./AddServer.jsx";
import CodeBlock from "./CodeBlock.jsx";

// Only what can be used is listed: a server that answers, or that answers and waits for its one command to be run
const SHOWN = ["Ready", "NotPrepared"];

// The command to run on a server, once. This computer itself has the file already, where the command looks for it
function Help({ server }) {
  if (server.status !== "NotPrepared") return null;
  const linux = server.system === "Linux";
  const here = !linux && ["localhost", "127.0.0.1"].includes(server.address);
  return (
    <div className="server-note">
      {t(linux ? "Run this once on the server, as root:" : "Run this once on the server, as administrator:")}
      <CodeBlock code={here ? `./tools/Install-LambekEndpoint.ps1 -Name ${server.name}` : installCommand(server.name, linux)} />
    </div>
  );
}

// How each server answered the last time, kept on this computer: the page opens with it, then asks them again
const KEPT = "lambek.servers.status";
let last = null;

function withStatus(result) {
  const kept = load(KEPT, {});
  return { ...result, servers: result.servers.map((server) => (server.status ? server : { ...server, status: kept[server.name] ?? null })) };
}

function remember(result) {
  if (result.servers.some((server) => server.status)) save(KEPT, Object.fromEntries(result.servers.map((server) => [server.name, server.status])));
  return (last = withStatus(result));
}

// Read once when the engine is ready, so the page never opens empty (the servers are not asked yet)
export function preloadServers() {
  return lambek("servers")
    .then(remember)
    .catch(() => {});
}

// The servers Lambek may work on. Like the MCP config, the user writes them in a file (servers.psd1); this page shows
// the ones that can be used
export default function Servers() {
  const [data, setData] = useState(last);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);

  async function ask() {
    setBusy(true);
    setError(null);
    try {
      setData(remember(await lambek("servers", { refresh: true })));
    } catch (problem) {
      setError(String(problem));
    } finally {
      setBusy(false);
    }
  }

  useEffect(() => {
    ask();
  }, []);

  async function openFile() {
    const result = await lambek("servers", { create: true });
    setData(remember(result));
    await openPath(result.path);
  }

  const shown = data?.servers.filter((server) => SHOWN.includes(server.status)) ?? [];

  return (
    <>
      <div className="settings-card">
        <div className="setting-row file-row">
          <div className="server-what">
            <b>{t("File")}</b>
            <span className="path" title={data?.path}>
              {data?.path}
            </span>
          </div>
          <button className="button" onClick={openFile}>
            <FileCog size={14} /> {t("Open file")}
          </button>
          <button className="button" onClick={ask} disabled={busy}>
            <RefreshCw size={14} className={busy ? "spin" : ""} /> {t("Reload")}
          </button>
        </div>

        {(error || data?.error) && (
          <div className="setting-row">
            <p className="error">{error ?? data.error}</p>
          </div>
        )}

        {data && !data.error && data.servers.length === 0 && (
          <div className="setting-row settings-none">{t("No server yet.")}</div>
        )}

        {!busy && !error && data?.servers.length > 0 && shown.length === 0 && <div className="setting-row settings-none">{t("No server answers. Check that they are on, then reload.")}</div>}

        {/* One row a server: its name and its address, then what it needs, if anything */}
        {shown.map((server) => (
          <div key={server.name} className="setting-row server-row">
            {server.system === "Linux" ? <SquareTerminal size={18} aria-hidden="true" /> : <Monitor size={18} aria-hidden="true" />}
            <div className="server-what">
              <b>{server.name}</b>
              <span>{server.address}:{server.port}</span>
            </div>
            <Help server={server} />
          </div>
        ))}
      </div>

      {data && (
        <>
          <h4 className="settings-title">{t("Add a server")}</h4>
          <div className="settings-card">
            <AddServer path={data.path} taken={data.servers.map((server) => server.name)} />
          </div>
        </>
      )}
    </>
  );
}

import { useEffect, useState } from "react";
import { FileCog, RefreshCw } from "lucide-react";
import { lambek, openPath } from "../lambek.js";
import { t } from "../i18n.js";

// Known only after a reload, which tests every server
const STATUS = {
  Ready: "Ready",
  NotPrepared: "Not installed",
  Failed: "Error",
  Unreachable: "Unreachable",
  NotSupported: "Not supported yet",
};
const EXAMPLE = `@{
    WIN01 = @{
        Address   = 'localhost'
        Transport = 'WinRM'
        Roots     = 'C:\\LambekLab'
        Protected = 'C:\\LambekLab\\keep'
    }
}`;

// What the page last showed, kept while the page is closed: it opens with it at once and reads the file again quietly
let last = null;

// Read once when the engine is ready, so the page never opens empty
export function preloadServers() {
  return lambek("servers")
    .then((result) => (last = result))
    .catch(() => {});
}

// The servers Lambek may work on. Like the MCP config, the user writes them in a file (servers.psd1); this page shows
// them and tests them
export default function Servers() {
  const [data, setData] = useState(last);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);

  // Only Reload shows that it works; opening the page reads the file without a sign
  async function load(params = {}, quiet = false) {
    if (!quiet) setBusy(true);
    setError(null);
    try {
      const result = await lambek("servers", params);
      // A quiet read keeps the states of the last reload (it does not test)
      if (quiet && last) {
        const tested = Object.fromEntries(last.servers.map((server) => [server.name, server]));
        result.servers = result.servers.map((server) =>
          tested[server.name]?.status
            ? {
                ...server,
                status: tested[server.name].status,
                message: tested[server.name].message,
              }
            : server,
        );
      }
      last = result;
      setData(result);
    } catch (problem) {
      setError(String(problem));
    } finally {
      if (!quiet) setBusy(false);
    }
  }

  useEffect(() => {
    load({}, true);
  }, []);

  const tested = data?.servers.some((server) => server.status);

  async function openFile() {
    const result = await lambek("servers", { create: true });
    last = result;
    setData(result);
    await openPath(result.path);
  }

  return (
    <section className="connector-section">
      <div className="section-head">
        <h2>{t("Servers")}</h2>
        <p className="lede">
          {t(
            "Windows (WinRM) and Linux (SSH) servers Lambek can act on, with the same preview and approval.",
          )}
        </p>
      </div>

      <div className="tools-bar">
        <span className="path" title={data?.path}>
          {data?.path}
        </span>
        <button className="button ghost" onClick={openFile}>
          <FileCog size={14} /> {t("Open file")}
        </button>
        <button className="button" onClick={() => load({ refresh: true })} disabled={busy}>
          <RefreshCw size={14} className={busy ? "spin" : ""} /> {t("Reload")}
        </button>
      </div>

      {error && <p className="error">{error}</p>}
      {data?.error && <p className="error">{data.error}</p>}

      {data && !data.error && data.servers.length === 0 && (
        <div className="empty-state">
          {t("No servers yet. Add them to the file in the format below, then reload:")}
          <pre className="code">{EXAMPLE}</pre>
        </div>
      )}

      {data?.servers.length > 0 && (
        <table className="server-table">
          <thead>
            <tr>
              <th>{t("Name")}</th>
              <th>{t("Address")}</th>
              <th>{t("Groups")}</th>
              {tested && <th>{t("Status")}</th>}
            </tr>
          </thead>
          <tbody>
            {data.servers.map((server, index) => (
              <tr key={server.name} className="row-write" style={{ "--i": index }}>
                <td>{server.name}</td>
                <td>
                  <code>
                    {server.address}:{server.port}
                  </code>
                </td>
                <td>{server.groups.join(", ")}</td>
                {tested && (
                  <td key={server.status ?? ""} className="cell-write">
                    {STATUS[server.status] ? t(STATUS[server.status]) : ""}
                  </td>
                )}
              </tr>
            ))}
          </tbody>
        </table>
      )}

      {data?.servers
        .filter((server) => ["NotPrepared", "Failed", "Unreachable"].includes(server.status))
        .map((server) => (
          <p key={server.name} className="server-note">
            {server.status === "NotPrepared" && server.system === "Linux" ? (
              <>
                {t(
                  "{0}: run once, as root, on the server, with your inventory and your public key:",
                  server.name,
                )}{" "}
                <code>
                  sudo pwsh ./tools/Install-LambekEndpoint.ps1 -Name {server.name} -Inventory
                  servers.psd1 -PublicKeyFile id_ed25519.pub
                </code>
              </>
            ) : server.status === "NotPrepared" ? (
              <>
                {t("{0}: run once, as administrator, on the server:", server.name)}{" "}
                <code>./tools/Install-LambekEndpoint.ps1 -Name {server.name}</code>
              </>
            ) : (
              t("{0}: {1}", server.name, server.message ?? "")
            )}
          </p>
        ))}
    </section>
  );
}

import { useState } from "react";
import { ExternalLink } from "lucide-react";
import { appVersion, checkForUpdates, openUrl, REPOSITORY } from "../lambek.js";
import { t } from "../i18n.js";
import Dialog from "./Dialog.jsx";
import Row from "./Row.jsx";

// What the window leads to, as in any app: the code, what may be done with it, who is thanked, and where to say that
// something is wrong
const LINKS = [
  ["Source code", ""],
  ["License", "/blob/main/LICENSE"],
  ["Acknowledgements", "#acknowledgements"],
  ["Report a problem", "/issues"],
];

const FOUND = {
  checking: "Checking…",
  current: "Lambek is up to date.",
  none: "No version is published yet.",
  error: "GitHub does not answer. Check your connection, then try again.",
};

// The name, the version, whether there is a newer one (asked to GitHub only on a click), then the links and the rights
export default function About({ onClose }) {
  const [update, setUpdate] = useState(null);
  const newer = update?.state === "newer";

  async function check() {
    setUpdate({ state: "checking" });
    setUpdate(await checkForUpdates().catch(() => ({ state: "error" })));
  }

  return (
    <Dialog title={t("About Lambek")} onClose={onClose}>
      <div className="about">
        <h2 className="about-name">Lambek</h2>
        <p>{t("Version {0}", appVersion)}</p>
        <p>{t("Inspired by the mathematician Joachim Lambek")}</p>
      </div>
      <div className="settings-rows about-update" role="status">
        <Row title={t("Updates")} about={newer ? t("Version {0} is available.", update.latest) : t(FOUND[update?.state] ?? "The latest version is on GitHub.")}>
          <button className="button" disabled={update?.state === "checking"} onClick={newer ? () => openUrl(update.url) : check}>
            {newer ? t("Download") : t("Check")}
          </button>
        </Row>
      </div>
      <div className="about-links">
        {LINKS.map(([label, page]) => (
          <button key={label} onClick={() => openUrl(`https://github.com/${REPOSITORY}${page}`)}>
            {t(label)}
            <ExternalLink size={14} aria-hidden="true" />
          </button>
        ))}
      </div>
      <p className="about-rights">© 2026 Amin Gharbaoui</p>
    </Dialog>
  );
}

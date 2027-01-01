import { useState } from "react";
import { X } from "lucide-react";
import { t } from "../i18n.js";
import useEngine from "../useEngine.js";
import Row from "./Row.jsx";
import SubPage from "./SubPage.jsx";
import Switch from "./Switch.jsx";

// What Lambek may do: ask online, and work in folders of this computer. A folder is given in a chat, when a request needs
// it; those given open in the place of the page, to take them back
export default function Permissions() {
  const [folders, ask, failed] = useEngine("access");
  const [options, choose, refused] = useEngine("settings");
  const [open, setOpen] = useState(false);
  const given = folders ?? [];
  const problem = failed ?? refused;

  // One folder, or all of them: each answer is the list of those left, and the last one is shown
  function revoke(gone) {
    const left = given.filter((folder) => !gone.includes(folder));
    for (const { path } of gone) ask({ path, revoke: true }, left);
  }

  if (open) {
    return (
      <SubPage title={t("Folders")} onBack={() => setOpen(false)}>
        {problem && <p className="error">{problem}</p>}
        {folders && given.length === 0 && <p className="settings-none">{t("No folder yet.")}</p>}
        <div className="settings-rows">
          {given.map((folder) => (
            <div className="setting-row" key={folder.path}>
              <span className="path">{folder.path}</span>
              <button type="button" className="icon-button" onClick={() => revoke([folder])} aria-label={t("Remove {0}", folder.path)} title={t("Remove")}>
                <X size={16} />
              </button>
            </div>
          ))}
        </div>
      </SubPage>
    );
  }

  return (
    <>
      <h3>{t("Permissions")}</h3>
      {problem && <p className="error">{problem}</p>}
      <div className="settings-rows">
        <Row title={t("Search online")} about={t("For questions about the world, on Wikidata. Only the name you ask about is sent.")}>
          <Switch label={t("Search online")} on={options.online && !options.offline} disabled={options.offline} onChange={(on) => choose({ online: on }, { ...options, online: on })} />
        </Row>
        <Row title={t("Folders")} about={t("Lambek asks before using a new one.")}>
          <button type="button" className="button" onClick={() => setOpen(true)}>
            {t("Manage")}
          </button>
        </Row>
        <Row title={t("Reset permissions")} about={t("Remove every folder. Lambek will ask again when it needs one.")}>
          <button type="button" className="button" disabled={Boolean(folders) && given.length === 0} onClick={() => revoke(given)}>
            {t("Reset")}
          </button>
        </Row>
      </div>
    </>
  );
}

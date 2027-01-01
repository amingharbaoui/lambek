import { Monitor, SquareTerminal } from "lucide-react";
import { t } from "../i18n.js";
import Guide from "./Guide.jsx";

const CLONE = "git clone https://github.com/amingharbaoui/lambek.git";

// What a server runs once, from the folder servers.psd1 (and the key of this computer, on Linux) was copied to
export function installCommand(name, linux) {
  const script = "lambek/tools/Install-LambekEndpoint.ps1";
  return linux ? `${CLONE}\nsudo pwsh ./${script} -Name ${name} -Inventory ./servers.psd1 -PublicKeyFile ./id_ed25519.pub` : `${CLONE}\n./${script} -Name ${name} -Inventory ./servers.psd1`;
}

function entry(name, address, transport, folder) {
  return `${name} = @{\n    Address   = '${address}'\n    Transport = '${transport}'\n    Roots     = '${folder}'\n}`;
}

// The first name no server of the file has: WIN01, then WIN02
function freeName(prefix, taken) {
  for (let number = 1; ; number++) {
    const name = `${prefix}${String(number).padStart(2, "0")}`;
    if (!taken.includes(name)) return name;
  }
}

function stepsOf(linux, path, taken) {
  const name = freeName(linux ? "LNX" : "WIN", taken);
  if (!linux) {
    return [
      [t("Open the file and add this before the last }, with your values:"), entry(name, "SERVER01", "WinRM", "C:\\Data")],
      [t("Copy the file to the server.")],
      [t("On the server, open PowerShell 7 as administrator in that folder, then run:"), installCommand(name, false)],
    ];
  }
  return [
    [t("Open the file and add this before the last }, with your values:"), entry(name, "192.168.1.20", "SSH", "/srv/data")],
    [t("Create an SSH key on this computer if it has none:"), "ssh-keygen -t ed25519"],
    [t("Copy the file and the key to the server, with your user name:"), `scp "${path}" "$HOME/.ssh/id_ed25519.pub" user@192.168.1.20:`],
    [t("On the server, with PowerShell 7 installed, run:"), installCommand(name, true)],
  ];
}

// How to connect a new server, step by step, each with what to copy
export default function AddServer({ path, taken }) {
  return [false, true].map((linux) => (
    <Guide
      key={linux ? "linux" : "windows"}
      icon={linux ? SquareTerminal : Monitor}
      title={t(linux ? "Linux server" : "Windows server")}
      steps={[...stepsOf(linux, path, taken), [t("Reload. The server appears above.")]]}
    />
  ));
}

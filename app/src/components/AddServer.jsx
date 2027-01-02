import { Monitor, SquareTerminal } from "lucide-react";
import { t } from "../i18n.js";
import Guide from "./Guide.jsx";

// (a new server has no Git: Lambek comes as a zip, unpacked in lambek-main)
const DOWNLOAD = "irm https://github.com/amingharbaoui/lambek/archive/refs/heads/main.zip -OutFile lambek.zip\nExpand-Archive lambek.zip . -Force";
const POWERSHELL = 'iex "& { $(irm https://aka.ms/install-powershell.ps1) } -UseMSI -Quiet"';
const CLONE = "git clone https://github.com/amingharbaoui/lambek.git";

// What a server runs once, from the folder servers.psd1 (and the key of this computer, on Linux) was copied to
export function installCommand(name, linux) {
  const script = "tools/Install-LambekEndpoint.ps1";
  return linux
    ? `${CLONE}\nsudo pwsh ./lambek/${script} -Name ${name} -Inventory ./servers.psd1 -PublicKeyFile ./id_ed25519.pub`
    : `${DOWNLOAD}\n./lambek-main/${script} -Name ${name} -Inventory ./servers.psd1`;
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
    // (Windows keeps the account of the server, by its name: Lambek never sees the password)
    const trust = `Start-Service WinRM\nSet-Item WSMan:\\localhost\\Client\\TrustedHosts -Value SERVER01 -Concatenate -Force\ncmdkey /add:SERVER01 /user:SERVER01\\Administrator /pass`;
    return [
      [t("Open the file and add this before the last }, with your values:"), entry(name, "SERVER01", "WinRM", "C:\\Data")],
      [t("On the server, open PowerShell as administrator and install PowerShell 7:"), POWERSHELL],
      [t("Copy the file to the server.")],
      [t("On the server, open PowerShell 7 as administrator in that folder, then run:"), installCommand(name, false)],
      [t("On this computer, open PowerShell as administrator and run this once. Windows asks for the password of the server and keeps it:"), trust],
      [t("If this computer does not find the server by its name, give it its address:"), 'Add-Content C:\\Windows\\System32\\drivers\\etc\\hosts "`n192.168.1.20 SERVER01"'],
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

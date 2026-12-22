import { Fragment, useCallback, useEffect, useMemo, useRef, useState } from "react";
import { ArrowLeft, ArrowRight, Minus, PanelLeft, Plus, Upload, X } from "lucide-react";
import { GhostNodes } from "./components/Icons.jsx";
import AppMenu from "./components/AppMenu.jsx";
import WindowControls from "./components/WindowControls.jsx";
import Dialog from "./components/Dialog.jsx";
import { appVersion, checkForUpdates, closeWindow, engineStatus, lambek, onFileDrop, onProgress, openUrl, pickFiles, REPOSITORY, stopEngine, toAttachment, toggleFullscreen, withAttachments } from "./lambek.js";
import useTheme from "./useTheme.js";
import { keys as keyLabel, platform } from "./platform.js";
import useChats from "./useChats.js";
import { load, save } from "./storage.js";
import { CLOCK_CHANGED } from "./clock.js";
import Sidebar, { chatOrder, PointMenu } from "./components/Sidebar.jsx";
import Toast from "./components/Toast.jsx";
import ChatHeading from "./components/ChatHeading.jsx";
import Home from "./components/Home.jsx";
import Composer from "./components/Composer.jsx";
import Tools, { preloadConnectors } from "./components/Tools.jsx";
import Settings from "./components/Settings.jsx";
import Decision, { Decision as Choice } from "./components/Decision.jsx";
import { Answer, Request, WaitingRequest } from "./components/Message.jsx";
import Selection from "./components/Selection.jsx";
import { language as uiLanguage, t } from "./i18n.js";


const SHORTCUTS = [
  ["Enter", t("Send")],
  ["Shift+Enter", t("New line")],
  ["Esc", t("Stop, or back to the chat")],
  ["Ctrl+N", t("New chat")],
  ["Ctrl+Shift+N", t("Incognito")],
  ["Ctrl+O", t("Add files")],
  ["Ctrl+B", t("Sidebar")],
  ["Ctrl+K", t("Search chats")],
  ["Ctrl+,", t("Settings")],
  ["Ctrl+/", t("Keyboard shortcuts")],
  ["Ctrl+Tab", t("Next chat")],
  [platform === "mac" ? "Ctrl+[ / Ctrl+]" : "Alt+Left / Alt+Right", t("Back, forward")],
  ["Ctrl+= / Ctrl+-", t("Zoom in, zoom out")],
  [platform === "mac" ? "Control+Ctrl+F" : "F11", t("Full screen")],
];

const ZOOMS = [0.8, 0.9, 1, 1.1, 1.25, 1.5];
// The sizes of the text of the chat, in px (15 by default); the rest of the window keeps its size
const TEXT_SIZES = [12, 13, 14, 15, 16, 17, 18, 20, 22, 24];
const TEXT_SIZE = 15;
const BACK_KEYS = keyLabel(platform === "mac" ? "Ctrl+[" : "Alt+Left");
const FORWARD_KEYS = keyLabel(platform === "mac" ? "Ctrl+]" : "Alt+Right");


// Results keep at most this many rows; a chat above these sizes is compacted
const KEPT_ROWS = 500;
const LONG_CHAT_BYTES = 1500000;
const LONG_CHAT_MESSAGES = 80;
const RECENT_MESSAGES = 20;

function keepRows(execution) {
  return {
    ...execution,
    steps: execution.steps.map((step) =>
      Array.isArray(step.output) && step.output.length > KEPT_ROWS ? { ...step, output: step.output.slice(0, KEPT_ROWS), total: step.output.length } : step,
    ),
  };
}

// An old answer keeps its text, but not its rows, files, and details
function shrink(message) {
  const patch = { compacted: true, events: [] };
  if (message.execution) {
    patch.execution = {
      ...message.execution,
      steps: message.execution.steps.map((step) =>
        Array.isArray(step.output) ? { ...step, output: step.output.slice(0, 20), total: step.total ?? step.output.length } : step,
      ),
    };
  }
  if (message.simulation) patch.simulation = { ...message.simulation, steps: message.simulation.steps.map((step) => ({ ...step, affected: step.affected.slice(0, 20) })) };
  if (message.plan?.trace) patch.plan = { ...message.plan, trace: [] };
  return patch;
}

// Undo, copy, paste... on the text field that has the focus
function editCommand(command) {
  if (command === "paste") {
    navigator.clipboard
      ?.readText()
      .then((text) => document.execCommand("insertText", false, text))
      .catch(() => {});
    return;
  }
  document.execCommand(command);
}

// The name of a chat, from what its first plan does; the whole text, the screen cuts it where it must
function summarize(plan) {
  const sentences = plan.sentences ?? [];
  if (sentences.length === 0) return plan.steps?.find((step) => step.title)?.title ?? t("New chat");
  const text = sentences[0].replace(/\s+/g, " ").trim();
  const first = text.charAt(0).toUpperCase() + text.slice(1);
  return sentences.length > 1 ? `${first} + ${sentences.length - 1} more` : first;
}

// An answer whose plan gave the chat its name
function namesChat(message) {
  return message.plan?.status === "Ready" && message.plan.steps?.some((step) => step.action);
}

// What the status under a message says for each stage the engine reports

const STAGE_WORDS = {
  Split: () => t("Reading your request"),
  Read: (step) => t("Reading step {0}", step),
  Match: (step) => t("Matching step {0} to an action", step),
  Check: (step) => t("Checking step {0}", step),
  Order: () => t("Ordering the steps"),
  Simulate: (step) => t("Simulating step {0}", step),
  Run: (step) => t("Running step {0}", step),
};

function simulationDetail(simulation) {
  const count = simulation.steps.reduce((sum, step) => sum + step.count, 0);
  return `${simulation.status.toLowerCase()}, ${count} item(s)${simulation.confirmationCode ? `, code ${simulation.confirmationCode}` : ""}`;
}

// Whether a simulated plan waits for a yes: changes do, unless all they do is add what is not there yet
const asks = (simulation) => simulation.asks ?? simulation.risk !== "low";

export default function App() {
  const [incognito, setIncognito] = useState(false);
  const theme = useTheme(incognito);
  const chats = useChats(incognito);
  const [sidebarOpen, setSidebarOpen] = useState(() => load("lambek.sidebar", true));
  const [view, setView] = useState("chat");
  const [engine, setEngine] = useState(null);
  const [categories, setCategories] = useState([]);
  const [draft, setDraft] = useState("");
  const [focusToken, setFocusToken] = useState(0);
  const [textMenu, setTextMenu] = useState(null);
  // (the times are written again when the settings change how: 24 or 12 hours, the time zone)
  const [, setClockTick] = useState(0);
  useEffect(() => {
    const tick = () => setClockTick((value) => value + 1);
    window.addEventListener(CLOCK_CHANGED, tick);
    return () => window.removeEventListener(CLOCK_CHANGED, tick);
  }, []);


  // Like a native app, the right click opens the app's own menu, never the web one (no Print, no Inspect): copy what is
  // selected, cut and paste where one writes, select all, and reply to the words selected in the conversation
  useEffect(() => {
    const open = (event) => {
      // (a menu of the app's own already opened, as on a chat of the sidebar)
      if (event.defaultPrevented) return;
      event.preventDefault();
      const field = event.target.closest?.("input, textarea, [contenteditable='true']");
      const selected = String(window.getSelection?.() ?? "").replace(/\s+/g, " ").trim();
      const turns = document.querySelector(".turns");
      const range = window.getSelection?.().rangeCount ? window.getSelection().getRangeAt(0) : null;
      const inChat = Boolean(selected && turns && range && (turns.contains(range.commonAncestorContainer) || range.intersectsNode(turns)));
      const items = [];
      if (field) {
        const start = field.selectionStart ?? 0;
        const some = field.selectionEnd != null ? field.selectionEnd > start : Boolean(selected);
        if (some) items.push({ label: t("Cut"), onSelect: () => editCommand("cut") });
        if (some) items.push({ label: t("Copy"), onSelect: () => editCommand("copy") });
        items.push({ label: t("Paste"), onSelect: () => editCommand("paste") });
        items.push({ label: t("Select all"), onSelect: () => editCommand("selectAll") });
      } else if (selected) {
        items.push({ label: t("Copy"), onSelect: () => editCommand("copy") });
        if (turns) {
          items.push({
            label: t("Select all"),
            onSelect: () => {
              const all = document.createRange();
              all.selectNodeContents(turns);
              window.getSelection()?.removeAllRanges();
              window.getSelection()?.addRange(all);
            },
          });
        }
        if (inChat) {
          items.push({ separator: "reply" });
          // (the box of Selection.jsx, opened on the words selected)
          items.push({ label: t("Reply"), onSelect: () => window.dispatchEvent(new Event("lambek:reply")) });
        }
      }
      if (items.length > 0) setTextMenu({ at: { x: event.clientX, y: event.clientY }, items });
    };
    document.addEventListener("contextmenu", open);
    return () => document.removeEventListener("contextmenu", open);
  }, []);
  const [attachments, setAttachments] = useState([]);
  const [dragging, setDragging] = useState(false);
  const [selectedStep, setSelectedStep] = useState(null);
  const [graphMessageId, setGraphMessageId] = useState(null);
  // Messages sent while Lambek works: each waits its turn, in its own chat, and goes as soon as Lambek is free
  const [queue, setQueue] = useState([]);
  const [peek, setPeek] = useState(false);
  const [dialog, setDialog] = useState(null);
  const [update, setUpdate] = useState(null);
  const [zoom, setZoom] = useState(() => load("lambek.zoom", 1));
  const [textSize, setTextSize] = useState(() => (TEXT_SIZES.includes(load("lambek.chatText", TEXT_SIZE)) ? load("lambek.chatText", TEXT_SIZE) : TEXT_SIZE));
  const history = useRef({ stack: [{ chatId: null, view: "chat" }], index: 0 });
  const [canGo, setCanGo] = useState({ back: false, forward: false });
  const bottom = useRef(null);
  const conversation = useRef(null);
  const atBottom = useRef(true);
  const lastTop = useRef(0);
  const search = useRef(null);
  const peekTimer = useRef(null);
  const running = useRef(null);
  const stopped = useRef(new Set());
  const latestSetProgress = useRef(null);
  const latestSetServer = useRef(null);

  const messages = chats.current?.messages ?? [];
  const busyMessage = messages.find((message) => message.busy);
  const busy = Boolean(busyMessage);
  const lastPlanMessage = useMemo(() => [...messages].reverse().find((message) => message.plan?.steps.some((step) => step.action)), [messages]);
  const graphMessage = messages.find((message) => message.id === graphMessageId && message.plan) ?? lastPlanMessage;
  const focus = selectedStep && graphMessage ? graphMessage.plan.steps.find((step) => step.step === selectedStep) : null;

  // Engine, then what it can do
  const loadCategories = useCallback(() => {
    lambek("categories", { language: uiLanguage })
      .then(setCategories)
      .catch(() => setCategories([]));
  }, []);

  useEffect(() => {
    engineStatus()
      .then((ready) => {
        setEngine({ ok: true, version: ready.version, user: ready.user, error: ready.mcpError });
        loadCategories();
        preloadConnectors();
      })
      .catch((error) => setEngine({ ok: false, error: String(error) }));

  }, [loadCategories]);

  // Live stages from the engine
  useEffect(() => {
    let stopListening = () => {};
    onProgress((event) => {
      const current = running.current;
      // (a server says where it is: its row is written, the words of the status stay)
      if (current && event.server) {
        latestSetServer.current(current.chatId, current.messageId, event.server, event.state, event.count ?? -1);
        return;
      }
      const word = STAGE_WORDS[event.stage];
      if (current && word) latestSetProgress.current(current.chatId, current.messageId, word(event.step), event.percent, event.types ? { [event.step]: event.types } : null, event.stage, event.step);
    }).then((unlisten) => (stopListening = unlisten));
    return () => stopListening();
  }, []);

  // Files dropped on the window
  useEffect(() => {
    let stop = () => {};
    onFileDrop((payload) => {
      if (payload.type === "enter" || payload.type === "over") setDragging(true);
      if (payload.type === "leave") setDragging(false);
      if (payload.type === "drop") {
        setDragging(false);
        addAttachments(payload.paths.map((path) => toAttachment(path)));
      }
    }).then((unlisten) => (stop = unlisten));
    return () => stop();
  }, []);

  useEffect(() => {
    save("lambek.sidebar", sidebarOpen);
  }, [sidebarOpen]);

  useEffect(() => {
    document.documentElement.style.zoom = String(zoom);
    save("lambek.zoom", zoom);
  }, [zoom]);

  // The text of the chat alone takes its size, and its lines their height with it (23 px for 15 px)
  useEffect(() => {
    const root = document.documentElement.style;
    root.setProperty("--code", `${textSize}px`);
    root.setProperty("--code-line", `${Math.round(textSize * 1.5)}px`);
    save("lambek.chatText", textSize);
  }, [textSize]);

  function textBy(direction) {
    setTextSize((current) => TEXT_SIZES[Math.min(TEXT_SIZES.length - 1, Math.max(0, TEXT_SIZES.indexOf(current) + direction))]);
  }

  // The newest message and its status stay in view, unless the user reads higher up
  const lastBusy = Boolean(messages.at(-1)?.busy);
  const busyStage = `${busyMessage?.busy.word ?? ""}${Object.keys(busyMessage?.busy.types ?? {}).length}`;
  const shownChat = useRef(null);
  useEffect(() => {
    if (view !== "chat") return;
    const opened = shownChat.current !== chats.currentId;
    shownChat.current = chats.currentId;
    if (opened) {
      atBottom.current = true;
    }
    if (atBottom.current) bottom.current?.scrollIntoView({ behavior: opened ? "auto" : "smooth", block: "end" });
  }, [messages.length, lastBusy, busyStage, chats.currentId, view]);

  // Scrolling up leaves the bottom; coming back near it follows again
  function followScroll() {
    const box = conversation.current;
    if (!box) return;
    const near = box.scrollHeight - box.scrollTop - box.clientHeight < 80;
    if (near) atBottom.current = true;
    else if (box.scrollTop < lastTop.current - 2) atBottom.current = false;
    lastTop.current = box.scrollTop;
  }

  // Back and forward: every chat or view the user opens is a step
  useEffect(() => {
    const record = history.current;
    const here = record.stack[record.index];
    // Nothing new, or a step back or forward that already moved the index
    if (here.chatId === chats.currentId && here.view === view) return;
    record.stack = [...record.stack.slice(0, record.index + 1), { chatId: chats.currentId, view }].slice(-50);
    record.index = record.stack.length - 1;
    setCanGo({ back: record.index > 0, forward: false });
  }, [chats.currentId, view]);

  // Incognito has its own chats, so it starts its own history
  useEffect(() => {
    history.current = { stack: [{ chatId: null, view: "chat" }], index: 0 };
    setCanGo({ back: false, forward: false });
  }, [incognito]);

  function go(step) {
    const record = history.current;
    const exists = (place) => !place.chatId || chats.chats.some((chat) => chat.id === place.chatId);
    let target = record.index + step;
    while (target >= 0 && target < record.stack.length && !exists(record.stack[target])) target += step;
    if (target < 0 || target >= record.stack.length) return;

    const place = record.stack[target];
    record.index = target;
    chats.open(place.chatId);
    setView(place.view);
    setSelectedStep(null);
    setCanGo({ back: target > 0, forward: target < record.stack.length - 1 });
  }

  // A message that cannot wait: what Lambek does is stopped, the message goes at once, and what was stopped is asked
  // again just after it (a run of changes already approved is not: it stays stopped, as with Stop)
  function sendNow(text, files) {
    const typed = text.trim();
    if (!typed && files.length === 0) return;
    const current = running.current;
    if (!busy || !current) {
      ask(text, files);
      return;
    }
    const stoppedMessage = messages.find((message) => message.id === current.messageId);
    const again = current.kind !== "run" && stoppedMessage?.request ? [{ id: `${Date.now()}-again`, chatId: current.chatId, text: stoppedMessage.request, files: [] }] : [];
    setQueue((others) => [{ id: `${Date.now()}-now`, chatId: chats.currentId, text: typed, files }, ...again, ...others]);
    stop();
  }

  // A waiting message taken back into the composer, to change it before it goes
  function editWaiting(item) {
    setQueue((current) => current.filter((other) => other.id !== item.id));
    setDraft((draft) => (draft.trim() ? `${draft}\n${item.text}` : item.text));
    if (item.files.length > 0) setAttachments((current) => [...current, ...item.files]);
    setFocusToken((token) => token + 1);
  }

  // What waits in this chat goes as soon as Lambek is free, all of it at once, one line each, so one answer takes it
  // all (with its own files; the draft is kept)
  const waitingHere = queue.filter((item) => item.chatId === chats.currentId);
  useEffect(() => {
    if (busy || waitingHere.length === 0) return;
    const ids = new Set(waitingHere.map((item) => item.id));
    setQueue((current) => current.filter((item) => !ids.has(item.id)));
    ask(waitingHere.map((item) => item.text).join("\n"), waitingHere.flatMap((item) => item.files));
  });

  // Typing in the chat, outside the bubble, writes in the bubble: a letter or a paste moves the focus there first, and
  // the browser puts the text where the focus now is. Never a shortcut, never in a field, a dialog or another page
  useEffect(() => {
    function onType(event) {
      if (view !== "chat" || dialog || event.defaultPrevented || event.altKey || event.isComposing) return;
      const paste = (event.ctrlKey || event.metaKey) && event.key.toLowerCase() === "v";
      if (!paste && (event.ctrlKey || event.metaKey || event.key.length !== 1)) return;
      const here = document.activeElement;
      if (here && (here.isContentEditable || ["INPUT", "TEXTAREA", "SELECT"].includes(here.tagName))) return;
      if (here?.closest?.("[role=menu], [role=dialog]")) return;
      const field = document.querySelector(".composer textarea");
      if (!field) return;
      field.focus();
      field.setSelectionRange(field.value.length, field.value.length);
    }
    document.addEventListener("keydown", onType);
    return () => document.removeEventListener("keydown", onType);
  }, [view, dialog]);

  // Keyboard shortcuts
  useEffect(() => {
    function onKey(event) {
      const mod = event.ctrlKey || event.metaKey;
      const key = event.key.toLowerCase();
      const back = platform === "mac" ? event.metaKey && key === "[" : event.altKey && key === "arrowleft";
      const forward = platform === "mac" ? event.metaKey && key === "]" : event.altKey && key === "arrowright";
      if (back || forward) {
        event.preventDefault();
        go(back ? -1 : 1);
      } else if (mod && event.shiftKey && key === "n") {
        event.preventDefault();
        toggleIncognito();
      } else if (mod && key === "n") {
        event.preventDefault();
        newChat();
      } else if (mod && key === "b") {
        event.preventDefault();
        setSidebarOpen((open) => !open);
      } else if (mod && key === "/") {
        event.preventDefault();
        setDialog("keys");
      } else if (mod && key === ",") {
        event.preventDefault();
        setView("settings");
      } else if (mod && key === "k") {
        event.preventDefault();
        setSidebarOpen(true);
        setTimeout(() => search.current?.focus(), 0);
      } else if (mod && key === "o") {
        event.preventDefault();
        addFiles();
      } else if (mod && key === "tab") {
        event.preventDefault();
        goChat(event.shiftKey ? -1 : 1);
      } else if (mod && (key === "=" || key === "+")) {
        event.preventDefault();
        zoomBy(1);
      } else if (mod && key === "-") {
        event.preventDefault();
        zoomBy(-1);
      } else if (mod && key === "0") {
        event.preventDefault();
        setZoom(1);
      } else if (key === "f11" || (platform === "mac" && event.metaKey && event.ctrlKey && key === "f")) {
        event.preventDefault();
        toggleFullscreen().catch(() => {});
      } else if (mod && key === "q" && platform !== "windows") {
        event.preventDefault();
        closeWindow();
      } else if (key === "escape" && running.current) {
        stop();
      } else if (key === "escape" && view !== "chat") {
        setView("chat");
      } else if (key === "escape" && selectedStep) {
        setSelectedStep(null);
      }
    }
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  });

  function zoomBy(direction) {
    setZoom((current) => {
      const index = ZOOMS.indexOf(current);
      return ZOOMS[Math.min(ZOOMS.length - 1, Math.max(0, (index < 0 ? 2 : index) + direction))];
    });
  }

  async function addFiles() {
    addAttachments(await pickFiles());
    setFocusToken((token) => token + 1);
  }

  // Previous and next chat, in the order of the sidebar
  function goChat(direction) {
    const order = chatOrder(chats.chats);
    if (order.length === 0) return;
    const index = order.findIndex((chat) => chat.id === chats.currentId);
    const next = order[(index + direction + order.length) % order.length];
    chats.open(next.id);
    setView("chat");
  }

  async function findUpdates() {
    setUpdate({ state: "checking" });
    try {
      setUpdate(await checkForUpdates());
    } catch (error) {
      setUpdate({ state: "error", message: String(error.message ?? error) });
    }
  }

  function addAttachments(files) {
    setAttachments((current) => [...current, ...files.filter((file) => !current.some((item) => item.path === file.path))]);
  }

  function newChat() {
    chats.open(null);
    setView("chat");
    setSelectedStep(null);
    setGraphMessageId(null);
    setSelectedStep(null);
    setFocusToken((token) => token + 1);
  }

  function toggleIncognito() {
    setIncognito((value) => !value);
    setView("chat");
    setSelectedStep(null);
    setGraphMessageId(null);
    setSelectedStep(null);
  }

  // Sidebar: hovering its button or the left edge shows it above the chat, a click pins it
  function peekSidebar(open) {
    if (sidebarOpen) return;
    clearTimeout(peekTimer.current);
    peekTimer.current = setTimeout(() => setPeek(open), open ? 90 : 280);
  }

  // Stop: the answer is dropped; a run also stops the engine, which starts again on the next request
  function stop() {
    const current = running.current;
    if (!current) return;
    stopped.current.add(current.messageId);
    running.current = null;
    const note = current.kind === "run" ? t("Stopped. Finished steps are in the audit log.") : t("Stopped.");
    chats.updateMessage(current.chatId, current.messageId, (message) => ({ busy: null, note, reading: message.busy?.types ?? message.reading }));
    if (current.kind === "run") stopEngine().catch(() => {});
  }

  // The status under a message follows what the engine is doing
  // (the stage and the step too, so the plan drawn in the answer shows the step being simulated or run)
  function setProgress(chatId, messageId, word, percent, types = null, stage = null, step = null) {
    chats.updateMessage(chatId, messageId, (message) =>
      message.busy ? { busy: { ...message.busy, word, percent, stage, step, types: types ? { ...message.busy.types, ...types } : message.busy.types } } : {},
    );
  }
  latestSetProgress.current = setProgress;

  // Where a server of the plan is, while Lambek works on it: its row in the answer is written from this
  function setServer(chatId, messageId, server, state, count) {
    chats.updateMessage(chatId, messageId, (message) =>
      message.busy ? { busy: { ...message.busy, servers: { ...message.busy.servers, [server]: { state, count } } } } : {},
    );
  }
  latestSetServer.current = setServer;

  // One engine call, shown as a working status on the message, then logged
  async function work(chatId, messageId, word, call, onResult, kind = "read") {
    const startedAt = performance.now();
    running.current = { chatId, messageId, word, kind };
    chats.updateMessage(chatId, messageId, { busy: { word, percent: null, startedAt }, error: null, note: null });
    try {
      const result = await call();
      if (stopped.current.delete(messageId)) return null;
      running.current = null;
      const ms = performance.now() - startedAt;
      chats.updateMessage(chatId, messageId, (message) => {
        const patch = onResult(result, message, ms);
        return { busy: null, ...patch, events: [...(message.events ?? []), ...(patch.events ?? [])] };
      });
      return result;
    } catch (error) {
      if (stopped.current.delete(messageId)) return null;
      running.current = null;
      chats.updateMessage(chatId, messageId, (message) => ({ busy: null, error: String(error), reading: message.busy?.types ?? message.reading }));
      return null;
    }
  }

  // A ready plan goes on by itself: reading and adding run, other changes wait for a yes or a code in the chat
  async function proceed(chatId, messageId, plan) {
    if (plan.status !== "Ready" || plan.steps.every((step) => step.output === "code")) return;
    const onlyTools = plan.steps.every((step) => step.output === "mcp");
    const simulation = await work(chatId, messageId, onlyTools ? t("Preparing the call") : t("Checking what will change"), () => lambek("simulate", { id: plan.id, language: uiLanguage }), (simulation, message, ms) => ({
      simulation,
      execution: null,
      events: [{ stage: "Simulate", label: simulation.status === "NeedsAccess" ? t("Waiting for access") : t("Simulated"), detail: simulationDetail(simulation), ms }],
    }));
    if (simulation?.status === "Ready" && !asks(simulation)) run(chatId, messageId, plan, simulation);
  }

  function run(chatId, messageId, plan, simulation, typedCode) {
    const servers = [...new Set(plan.steps.filter((step) => step.output === "mcp").map((step) => step.action.split(".")[0].replace(/^mcp-/, "")))];
    const doing = servers.length > 0 && plan.steps.every((step) => step.output === "mcp") ? t("Calling {0}", servers.join(", ")) : t("Running");
    const needsApproval = simulation.risk !== "low";
    return work(
      chatId,
      messageId,
      needsApproval ? t("Approving") : doing,
      async () => {
        if (needsApproval) {
          await lambek("approve", { id: plan.id, confirmation: typedCode ?? "" });
          setProgress(chatId, messageId, doing, null);
        }
        return lambek("run", { id: plan.id });
      },
      (execution, _message, ms) => ({
        plan,
        simulation,
        execution: keepRows(execution),
        events: [
          ...(needsApproval ? [{ stage: "Approve", detail: "approval bound to the plan hash and the files" }] : []),
          { stage: "Run", label: execution.status === "Completed" ? t("Ran") : t("Stopped"), detail: execution.reason ?? execution.status.toLowerCase(), ms },
        ],
      }),
      "run",
    );
  }

  // A long chat is compacted, with the only progress bar of the app
  const compacting = useRef(false);
  useEffect(() => {
    const chat = chats.current;
    if (!chat || busy || compacting.current) return;
    const older = chat.messages.slice(0, -RECENT_MESSAGES).filter((message) => message.role === "lambek" && !message.compacted && !message.busy);
    if (older.length === 0) return;
    const long = JSON.stringify(chat).length > LONG_CHAT_BYTES || chat.messages.length - (chat.compactedUpTo ?? 0) > LONG_CHAT_MESSAGES;
    if (long) compact(chat.id, chat.messages.length, older.map((message) => message.id));
  }, [messages]);

  async function compact(chatId, count, ids) {
    compacting.current = true;
    const word = t("Summarizing the chat…");
    const { messageId } = chats.addMessage({ role: "lambek", request: "" }, chatId);
    chats.updateMessage(chatId, messageId, { busy: { word, percent: 0, progress: true } });
    for (let index = 0; index < ids.length; index += 4) {
      for (const id of ids.slice(index, index + 4)) chats.updateMessage(chatId, id, shrink);
      chats.updateMessage(chatId, messageId, { busy: { word, percent: (Math.min(ids.length, index + 4) / ids.length) * 100, progress: true } });
      await new Promise((resolve) => setTimeout(resolve, 45));
    }
    chats.updateMessage(chatId, messageId, { busy: null, note: t("Earlier results were shortened.") });
    chats.updateChat(chatId, { compactedUpTo: count });
    compacting.current = false;
  }

  // The last plan that waits for a yes or a code
  const waiting = useMemo(() => {
    const message = [...messages].reverse().find((item) => item.role === "lambek" && !item.busy && (item.plan || item.answer));
    if (!message?.simulation || message.execution || message.cancelled || message.simulation.status !== "Ready" || !asks(message.simulation)) return null;
    // Nothing would change: there is nothing to confirm
    const changes = message.simulation.steps.some((step) => step.count > 0) || message.plan.steps.some((step) => step.output === "mcp");
    if (!changes) return null;
    return message;
  }, [messages]);

  // The last answer that asks a question with known answers ("Which log?"): Lambek offers them over the chat box
  const choosing = useMemo(() => {
    const message = messages.at(-1);
    if (message?.role !== "lambek" || message.busy || message.dismissed || message.plan?.status !== "NeedsInput") return null;
    const step = message.plan.steps.find((item) => item.offers?.length > 0);
    return step ? { message, step } : null;
  }, [messages]);

  // Every other question of Lambek in the last answer ("In which folder?", "did you mean ...?") is asked over the chat
  // box too, the same way: yes or no when a yes takes what it proposes, else the answer written on its free line
  const asking = useMemo(() => {
    const message = messages.at(-1);
    if (message?.role !== "lambek" || message.busy || message.dismissed || message.plan?.status !== "NeedsInput") return null;
    const step = message.plan.steps?.find((item) => item.questions?.length > 0 && !(item.offers?.length > 0));
    const acts = message.plan.steps?.some((item) => item.action);
    // (a request not understood, said otherwise: the question is the proposal itself)
    if (message.plan.suggestion && !acts) return { message, question: t("Did you mean “{0}”?", message.plan.suggestion), proposes: true };
    if (!step) return null;
    return { message, question: step.questions[0], proposes: Boolean(message.plan.suggestion) };
  }, [messages]);

  // The last answer that needs a folder Lambek has no access to yet: it asks over the chat box, as its other questions
  const granting = useMemo(() => {
    const message = messages.at(-1);
    if (message?.role !== "lambek" || message.busy || message.dismissed) return null;
    const needs = message.execution?.status === "NeedsAccess" ? message.execution : !message.execution && message.simulation?.status === "NeedsAccess" ? message.simulation : null;
    return needs?.access?.length > 0 ? { message, folders: needs.access } : null;
  }, [messages]);

  // Access given for good: kept by the engine, then the same plan checked again, as if asked once more
  async function grant({ message, folders }) {
    chats.updateMessage(chats.currentId, message.id, { dismissed: true });
    const said = folders.length === 1 ? t("Always for this folder") : t("Always for these folders");
    const { chatId } = chats.addMessage({ role: "user", text: said });
    const { messageId } = chats.addMessage({ role: "lambek", request: said, kind: "edit", plan: message.plan, title: message.title }, chatId);
    try {
      for (const path of folders) await lambek("access", { path });
    } catch (error) {
      chats.updateMessage(chatId, messageId, { error: String(error) });
      return;
    }
    proceed(chatId, messageId, message.plan);
  }

  // A choice picked: the value set in the plan as it is, or the start of the sentence it stands for put in the chat
  // box, to be finished ("list the .log files in " and the folder); the chat keeps what was picked, as if written
  // Skipped, the choice is Lambek's alone: the chat keeps "Skip" as what was said, and the answer says what Lambek chose
  async function pick({ message, step }, offer, skipped = false) {
    chats.updateMessage(chats.currentId, message.id, { dismissed: true });
    // (a choice that sends a request: the request written right, sent as if typed, so the person sees what is sent)
    if (offer.say && offer.send) return ask(offer.say);
    // (a choice to do nothing: nothing is sent, Lambek only says so, in the words the engine gave)
    if (offer.stop) {
      const said = skipped ? t("Skip") : offer.label;
      const { chatId } = chats.addMessage({ role: "user", text: said });
      chats.addMessage({ role: "lambek", request: said, chose: skipped ? offer.label : null, kind: "explain", answer: offer.reply }, chatId);
      return;
    }
    if (offer.say) {
      setDraft(offer.say);
      setFocusToken((token) => token + 1);
      return;
    }
    const said = skipped ? t("Skip") : offer.label;
    const { chatId } = chats.addMessage({ role: "user", text: said });
    const { messageId } = chats.addMessage({ role: "lambek", request: said, chose: skipped ? offer.label : null }, chatId);
    const result = await work(chatId, messageId, t("Reading your reply"), () => lambek("edit", { id: message.plan.id, step: step.step, name: offer.name, value: offer.value, server: offer.server ?? null }), (result, _message, ms) => ({
      kind: "edit",
      plan: result,
      title: message.title,
      elapsed: ms,
    }));
    if (result?.status === "Ready") proceed(chatId, messageId, result);
  }

  // From the composer, or an edited request that takes the place of the old one:
  // then only the messages before it count
  // A reply to words of the conversation (reply: the words, who said them, the message they are in) is shown with the
  // words quoted in it. Lambek reads the words of the reply alone (quoted words glued to them were read as a name or
  // a path), on the plan of the message answered: its own, or that of the answer to the request answered ("than 300
  // MB" under "than 100 MB" changes that plan)
  async function ask(text, sentFiles = null, before = null, reply = null) {
    const files = sentFiles ?? attachments;
    const typed = text.trim();
    const hasPlan = (message) => message?.plan?.steps?.some((item) => item.action);
    const index = reply?.message ? messages.findIndex((message) => message.id === reply.message) : -1;
    const answered = index >= 0 ? messages[index] : null;
    const answeredPlan = hasPlan(answered) ? answered : answered?.role === "user" && hasPlan(messages[index + 1]) ? messages[index + 1] : null;
    const quoted = reply?.text ? (reply.text.length > 300 ? `${reply.text.slice(0, 300)}…` : reply.text) : "";
    const request = withAttachments(typed, files);
    // (right after "did you mean ...?", the answer is to that question: a yes takes the request proposed)
    const proposing = !before && messages.at(-1)?.plan?.suggestion && !hasPlan(messages.at(-1)) ? messages.at(-1) : null;
    const target = answeredPlan ?? (before ? [...before].reverse().find((message) => message.plan?.steps.some((item) => item.action)) : (proposing ?? lastPlanMessage));
    const context = target?.plan.id;
    const step = focus?.step;
    const pending = before ? null : waiting;
    const language = chats.current?.language;
    const hasSummary = Boolean(chats.current?.summary) && (!before || before.some(namesChat));
    if (!typed && files.length === 0) return;
    if (!sentFiles) {
      setDraft("");
      setAttachments([]);
    }
    // Lambek is still at work: the message waits its turn
    if (busy && !before) {
      setQueue((current) => [...current, { id: `${Date.now()}-${current.length}`, chatId: chats.currentId, text: typed, files }]);
      return;
    }
    atBottom.current = true;

    const { chatId } = chats.addMessage({ role: "user", text: typed, attachments: files, ...(reply ? { quote: { text: quoted, said: reply.said } } : {}) });

    // The confirmation code of a plan that changes things: run it
    const code = pending?.simulation.confirmationCode;
    if (code && typed.toUpperCase() === code) {
      const { messageId } = chats.addMessage({ role: "lambek", request: typed }, chatId);
      run(chatId, messageId, pending.plan, pending.simulation, code);
      return;
    }

    const { messageId } = chats.addMessage({ role: "lambek", request }, chatId);

    // Files without a message: what Lambek can read from them
    if (!typed && files.length > 0) {
      const result = await work(chatId, messageId, t("Reading the files"), () => lambek("inspect", { paths: files.map((file) => file.path), language, incognito }), (result, _message, ms) => ({
        kind: "files",
        answer: result.answer,
        elapsed: ms,
      }));
      if (result?.language) chats.updateChat(chatId, { language: result.language });
      return;
    }

    const word = context ? t("Reading your reply") : t("Reading your request");
    const result = await work(chatId, messageId, word, () => lambek("ask", { text: request, context, step, language, incognito, chat: chatId }), (result, _message, ms) => {
      // The plan keeps the words of the request that created it
      const title = result.kind === "new" ? request : (target?.title ?? target?.request);
      if (result.kind === "explain") return { kind: "explain", answer: result.answer, elapsed: ms };
      if (result.kind === "run") return { kind: "run", answer: null, elapsed: ms };
      if (result.kind === "edit") setGraphMessageId(messageId);
      return { kind: result.kind, plan: result, title, elapsed: ms };
    });
    if (!result) return;
    if (result.language) chats.updateChat(chatId, { language: result.language });

    // A yes to a plan: run it, or ask for its code when it cannot be undone
    if (result.kind === "run" && target) {
      const ready = pending?.id === target.id ? pending : null;
      if (ready?.simulation.confirmationCode) {
        const answer = t("Type {0} to confirm.", ready.simulation.confirmationCode);
        chats.updateMessage(chatId, messageId, { answer });
      } else if (ready) {
        run(chatId, messageId, ready.plan, ready.simulation);
      } else {
        chats.updateMessage(chatId, messageId, { plan: target.plan, title: target.title });
        proceed(chatId, messageId, target.plan);
      }
      return;
    }

    // The first task of a chat gives it a short title
    if (!hasSummary && result.status === "Ready" && result.steps?.some((item) => item.action)) {
      chats.updateChat(chatId, { summary: summarize(result) });
    }

    if (result.status === "Ready") proceed(chatId, messageId, result);
  }

  // A reaction to an answer: shown under it, and read by Lambek as the words Unicode gives its emoji. It is never an
  // order (a thumb up under a plan does not run it) and nothing is learned from it; when Lambek has something to say
  // to it (what is wrong, after a thumb down), its words come as an answer. Taken back (emoji null), it is only removed
  async function react(message, emoji) {
    const chatId = chats.currentId;
    chats.updateMessage(chatId, message.id, { reaction: emoji ?? null });
    if (!emoji) return;
    try {
      const result = await lambek("react", { emoji, language: message.plan?.language ?? chats.current?.language ?? uiLanguage });
      if (result?.answer) {
        atBottom.current = true;
        chats.addMessage({ role: "lambek", kind: "reaction", answer: result.answer, reactionTo: message.id }, chatId);
      }
    } catch {
      // (the engine could not read it: the reaction stays shown, nothing else)
    }
  }

  // An edited request: the old one and what followed go, Lambek works on the new words in their place
  function editRequest(messageId, text, files) {
    const index = messages.findIndex((message) => message.id === messageId);
    if (index < 0 || busy) return;
    const before = messages.slice(0, index);
    const chatId = chats.currentId;
    chats.truncateFrom(chatId, messageId);
    // The chat was named after a plan that goes away: it takes the name of the next one
    if (!before.some(namesChat)) chats.updateChat(chatId, { summary: null, ...(before.length === 0 ? { title: text } : {}) });
    ask(text, files, before);
  }

  function pickExample(text) {
    setDraft(text);
    setFocusToken((token) => token + 1);
  }

  const composerFor = (compact) => (
    <Composer
      compact={compact}
      text={draft}
      onText={setDraft}
      busy={busy}
      onStop={stop}
      attachments={attachments}
      onAttach={addAttachments}
      onDetach={(path) => setAttachments((current) => current.filter((file) => file.path !== path))}
      onSend={ask}
      waiting={waitingHere.length}
      onSendNow={(text) => {
        // (Ctrl+Enter: all that waits, then the draft if there is one, go now, together)
        const ids = new Set(waitingHere.map((item) => item.id));
        const texts = [...waitingHere.map((item) => item.text), text].filter((line) => line.trim());
        const files = [...waitingHere.flatMap((item) => item.files), ...attachments];
        setQueue((current) => current.filter((item) => !ids.has(item.id)));
        setDraft("");
        setAttachments([]);
        sendNow(texts.join("\n"), files);
      }}
      onInsert={(text) => {
        setDraft(text);
        setFocusToken((token) => token + 1);
      }}
      onTools={() => setView("tools")}
      focus={focus}
      focusToken={focusToken}
      onClearFocus={() => setSelectedStep(null)}
      // (the words of every messaging app: plain, the same everywhere, a step chosen or not)
      placeholder={t("Write a message…")}
    />
  );

  const isHome = view === "chat" && messages.length === 0;

  // What the status bar reads of the chat: how long the last answer took (reading, then simulating and running if it
  // did), and how much the chat weighs as it is kept
  const numbers = useMemo(() => new Intl.NumberFormat(uiLanguage, { maximumFractionDigits: 1 }), []);
  const lastTook = useMemo(() => {
    const answer = [...messages].reverse().find((message) => message.role !== "user" && !message.busy && message.elapsed != null);
    if (!answer) return null;
    const ms = answer.elapsed + (answer.events ?? []).reduce((sum, event) => sum + (event.ms ?? 0), 0);
    return ms < 1000 ? t("{0} ms", Math.round(ms)) : t("{0} s", numbers.format(ms / 1000));
  }, [messages, numbers]);
  const weight = useMemo(() => {
    const bytes = chats.current ? new TextEncoder().encode(JSON.stringify(chats.current)).length : 0;
    return bytes < 1024 * 1024 ? t("{0} KB", numbers.format(bytes / 1024)) : t("{0} MB", numbers.format(bytes / (1024 * 1024)));
  }, [chats.current, numbers]);

  // What the status bar reads: how many lines the page has, and where the caret is while one
  // writes (line and column of the composer)
  const [lines, setLines] = useState(0);
  const [caret, setCaret] = useState(null);
  useEffect(() => {
    const page = conversation.current;
    if (!page) return setLines(0);
    // (counted again whenever the page changes: a message, a fold, a proof shown or hidden)
    const count = () =>
      setLines(
        page.querySelectorAll(".request .line, .answer-text p, .answer-text li, .answer .error, .answer .note, .answer .reply, .answer .reading").length +
          Math.max(0, page.querySelectorAll(".request").length - 1),
      );
    count();
    const watch = new MutationObserver(count);
    watch.observe(page, { childList: true, subtree: true });
    return () => watch.disconnect();
  }, [view, isHome, chats.current?.id]);
  useEffect(() => {
    const read = () => {
      const field = document.activeElement;
      if (!field || field.tagName !== "TEXTAREA" || !field.closest(".composer")) return setCaret(null);
      const before = field.value.slice(0, field.selectionStart ?? 0);
      setCaret({ line: before.split("\n").length, column: before.length - before.lastIndexOf("\n") });
    };
    document.addEventListener("selectionchange", read);
    document.addEventListener("input", read);
    document.addEventListener("focusin", read);
    document.addEventListener("focusout", read);
    return () => {
      document.removeEventListener("selectionchange", read);
      document.removeEventListener("input", read);
      document.removeEventListener("focusin", read);
      document.removeEventListener("focusout", read);
    };
  }, []);
  const pinned = !incognito && sidebarOpen;
  const peeking = !incognito && !sidebarOpen && peek;

  const menu = [
    {
      label: t("File"),
      items: [
        { label: t("New chat"), keys: "Ctrl+N", onSelect: newChat },
        { label: incognito ? t("Leave incognito") : t("New incognito chat"), keys: "Ctrl+Shift+N", onSelect: toggleIncognito },
        { separator: "exit" },
        { label: { windows: t("Exit"), mac: t("Quit Lambek"), linux: t("Quit") }[platform], keys: platform === "windows" ? "Alt+F4" : "Ctrl+Q", onSelect: () => closeWindow() },
      ],
    },
    {
      label: "Edit",
      items: [
        { label: t("Undo"), keys: "Ctrl+Z", onSelect: () => editCommand("undo") },
        { label: t("Redo"), keys: platform === "mac" ? "Ctrl+Shift+Z" : "Ctrl+Y", onSelect: () => editCommand("redo") },
        { separator: "clipboard" },
        { label: t("Cut"), keys: "Ctrl+X", onSelect: () => editCommand("cut") },
        { label: t("Copy"), keys: "Ctrl+C", onSelect: () => editCommand("copy") },
        { label: t("Paste"), keys: "Ctrl+V", onSelect: () => editCommand("paste") },
        { label: t("Select all"), keys: "Ctrl+A", onSelect: () => editCommand("selectAll") },
      ],
    },
    {
      label: t("View"),
      items: [
        { label: sidebarOpen ? t("Hide sidebar") : t("Show sidebar"), keys: "Ctrl+B", onSelect: () => setSidebarOpen(!sidebarOpen) },
        { separator: "zoom" },
        { label: t("Zoom in"), keys: "Ctrl+=", onSelect: () => zoomBy(1) },
        { label: t("Zoom out"), keys: "Ctrl+-", onSelect: () => zoomBy(-1) },
        { label: t("Actual size"), keys: "Ctrl+0", onSelect: () => setZoom(1) },
        { separator: "screen" },
        { label: platform === "mac" ? t("Enter full screen") : t("Full screen"), keys: platform === "mac" ? "Control+Ctrl+F" : "F11", onSelect: () => toggleFullscreen().catch(() => {}) },
      ],
    },
    {
      label: t("Go"),
      items: [
        { label: t("Back"), keys: platform === "mac" ? "Ctrl+[" : "Alt+Left", disabled: !canGo.back, onSelect: () => go(-1) },
        { label: t("Forward"), keys: platform === "mac" ? "Ctrl+]" : "Alt+Right", disabled: !canGo.forward, onSelect: () => go(1) },
        { separator: "history" },
        { label: t("Previous chat"), keys: "Ctrl+Shift+Tab", disabled: chats.chats.length < 2, onSelect: () => goChat(-1) },
        { label: t("Next chat"), keys: "Ctrl+Tab", disabled: chats.chats.length < 2, onSelect: () => goChat(1) },
        { separator: "search" },
        {
          label: t("Search chats"),
          keys: "Ctrl+K",
          onSelect: () => {
            setSidebarOpen(true);
            setTimeout(() => search.current?.focus(), 0);
          },
        },
      ],
    },
    {
      label: t("Help"),
      items: [
        { label: t("Keyboard shortcuts"), onSelect: () => setDialog("keys") },
        { label: t("Check for updates…"), onSelect: findUpdates },
        { label: t("About Lambek"), onSelect: () => setDialog("about") },
      ],
    },
  ];

  return (
    <div className={`app ${pinned ? "with-sidebar" : ""} ${peeking ? "peeking" : ""} ${incognito ? "incognito" : ""}`}>
      <header className="titlebar" data-tauri-drag-region>
        {incognito ? (
          <span className="incognito-title">
            <GhostNodes size={16} /> {t("Incognito")}
          </span>
        ) : (
          <div className="titlebar-start" data-tauri-drag-region>
            <AppMenu sections={menu} />
            <button
              className="icon-button"
              onClick={() => {
                setSidebarOpen(!sidebarOpen);
                setPeek(false);
              }}
              onMouseEnter={() => peekSidebar(true)}
              onMouseLeave={() => peekSidebar(false)}
              data-tip={sidebarOpen ? t("Hide sidebar") : t("Show sidebar")}
              data-keys={keyLabel("Ctrl+B")}
              aria-label={sidebarOpen ? t("Close sidebar") : t("Open sidebar")}
            >
              <PanelLeft size={16} />
            </button>
            <button className="icon-button" onClick={() => go(-1)} disabled={!canGo.back} data-tip={t("Back")} data-keys={BACK_KEYS} aria-label={t("Back")}>
              <ArrowLeft size={16} />
            </button>
            <button className="icon-button" onClick={() => go(1)} disabled={!canGo.forward} data-tip={t("Forward")} data-keys={FORWARD_KEYS} aria-label={t("Forward")}>
              <ArrowRight size={16} />
            </button>
          </div>
        )}
        <span className="titlebar-title" data-tauri-drag-region />
        {incognito ? (
          <button className="icon-button" onClick={toggleIncognito} data-tip={t("Leave incognito")} data-keys={keyLabel("Ctrl+Shift+N")} aria-label={t("Leave incognito")}>
            <X size={16} />
          </button>
        ) : (
          isHome && (
            <button className="icon-button" onClick={toggleIncognito} data-tip={t("Incognito")} data-keys={keyLabel("Ctrl+Shift+N")} aria-label={t("Incognito")}>
              <GhostNodes size={16} />
            </button>
          )
        )}
        <WindowControls />
      </header>

      {!incognito && !sidebarOpen && <div className="edge" onMouseEnter={() => peekSidebar(true)} onMouseLeave={() => peekSidebar(false)} />}

      {!incognito && (
        <Sidebar
          onEnter={() => peekSidebar(true)}
          onLeave={() => peekSidebar(false)}
          onNew={newChat}
          onTools={() => setView(view === "tools" ? "chat" : "tools")}
          toolsActive={view === "tools"}
          chats={chats.chats}
          currentId={view === "chat" ? chats.currentId : null}
          searchRef={search}
          onOpen={(id) => {
            chats.open(id);
            setView("chat");
            setSelectedStep(null);
            setGraphMessageId(null);
            setSelectedStep(null);
            setPeek(false);
          }}
          onRemove={chats.removeChat}
          onUpdate={chats.updateChat}
          account={{
            name: engine?.user,
            onSettings: () => setView("settings"),
            settingsKey: keyLabel("Ctrl+,"),
            onShortcuts: () => setDialog("keys"),
            shortcutsKey: keyLabel("Ctrl+/"),
            onUpdates: findUpdates,
            onAbout: () => setDialog("about"),
          }}
        />
      )}

      <main className="main">
        {/* The status bar of a chat, over its page: where one is (the chat, its name renamed by a click, its menu under
            the arrow), then what the editor reads (the lines or the caret, the messages, how long the last answer took,
            how much the chat weighs, the size of the text) */}
        {view === "chat" && !isHome && (
          <div className="statusbar">
            <span className="status-path">
              <span className="status-root">lambek</span>
              {!incognito && chats.current && (
                <>
                  <span className="crumb-sep" aria-hidden="true">›</span>
                  <ChatHeading chat={chats.current} onUpdate={chats.updateChat} onRemove={chats.removeChat} />
                </>
              )}
            </span>
            <span className="spacer" />
            <span className="status-facts">
              <span aria-hidden="true">{caret ? t("Ln {0}, Col {1}", caret.line, caret.column) : t(lines === 1 ? "{0} line" : "{0} lines", lines)}</span>
              {lastTook != null && <span aria-hidden="true">{lastTook}</span>}
              <span aria-hidden="true">{weight}</span>
              {/* The size of the text of the chat, and of it only: smaller, back to 15 px by a click on it, larger */}
              <span className="status-zoom">
                <button onClick={() => textBy(-1)} disabled={textSize <= TEXT_SIZES[0]} data-tip={t("Smaller text")} aria-label={t("Smaller text")}>
                  <Minus size={12} />
                </button>
                <button className="status-size" onClick={() => setTextSize(TEXT_SIZE)} data-tip={t("Default text size")} aria-label={t("Default text size")}>
                  {textSize} px
                </button>
                <button onClick={() => textBy(1)} disabled={textSize >= TEXT_SIZES.at(-1)} data-tip={t("Larger text")} aria-label={t("Larger text")}>
                  <Plus size={12} />
                </button>
              </span>
            </span>
          </div>
        )}
        {view === "tools" && <Tools onChanged={loadCategories} />}
        {view === "settings" && <Settings theme={theme.preference} onTheme={theme.choose} />}

        {view === "chat" &&
          (isHome ? (
            <Home
              incognito={incognito}
              categories={categories}
              engineError={engine && !engine.ok ? engine.error : null}
              onExample={pickExample}
              onTools={() => setView("tools")}
            >
              {composerFor(false)}
            </Home>
          ) : (
            <section className="conversation" ref={conversation} onScroll={followScroll}>
              <Selection
                page={conversation}
                onReply={(quote, text, files) => ask(text, files ?? [], null, quote)}
              />
              <div className="turns">
                {messages.map((message, index) => {
                  if (message.role === "user") {
                    return <Request key={message.id} message={message} busy={busy} onEdit={(text, files) => editRequest(message.id, text, files)} />;
                  }
                  return (
                    <Answer
                      key={message.id}
                      message={message}
                      before={message.kind === "edit" ? messages.slice(0, index).reverse().find((item) => item.plan?.steps?.some((step) => step.action))?.plan : null}
                      onSelectStep={(step) => {
                        setGraphMessageId(message.id);
                        setSelectedStep(step);
                      }}
                      onReact={message.busy ? null : react}
                      asked={asking?.message.id === message.id}
                    />
                  );
                })}
                {/* What was sent while Lambek works: lines of the page that wait their turn */}
                {waitingHere.map((item, index) => (
                  <WaitingRequest
                    key={item.id}
                    item={item}
                    last={index === waitingHere.length - 1}
                    onEdit={() => editWaiting(item)}
                    onRemove={() => setQueue((current) => current.filter((other) => other.id !== item.id))}
                  />
                ))}
                <div ref={bottom} className="turns-end" />
              </div>
            </section>
          ))}

        {!isHome && view !== "tools" && view !== "settings" ? (
          <footer className="dock">
            {/* A question of Lambek waits over the chat box: what a yes would do, and the choices */}
            {view === "chat" && choosing && !waiting && !busy && (
              <Choice
                key={choosing.message.id}
                question={choosing.step.questions[0] ?? choosing.message.plan.questions?.[0]}
                choices={choosing.step.offers.map((offer) => offer.label)}
                free
                quiet
                cancel={false}
                onSkip={
                  choosing.step.offers.some((offer) => offer.default)
                    ? () => pick(choosing, choosing.step.offers.find((offer) => offer.default), true)
                    : null
                }
                onPick={(index) => pick(choosing, choosing.step.offers[index])}
                onSay={(text) => {
                  // (a question for one server: what is written is the value for that server alone, checked again)
                  const server = choosing.step.offers.find((offer) => offer.server);
                  if (server) return pick(choosing, { ...server, label: text, value: text, default: false });
                  chats.updateMessage(chats.currentId, choosing.message.id, { dismissed: true });
                  ask(text);
                }}
                onCancel={() => chats.updateMessage(chats.currentId, choosing.message.id, { dismissed: true })}
              />
            )}
            {/* Any other question: yes or no for a proposal (yes sends it, no leaves everything as it is), else the
                answer written on the free line, sent as if typed in the chat box */}
            {view === "chat" && asking && !choosing && !waiting && !busy && (
              <Choice
                key={`question-${asking.message.id}`}
                question={asking.question}
                choices={asking.proposes ? [t("Yes"), t("No")] : []}
                free
                placeholder={asking.proposes ? null : t("Your answer…")}
                onPick={(index) => {
                  chats.updateMessage(chats.currentId, asking.message.id, { dismissed: true });
                  if (index === 0) ask(t("Yes"));
                }}
                onSay={(text) => {
                  chats.updateMessage(chats.currentId, asking.message.id, { dismissed: true });
                  ask(text);
                }}
                onCancel={() => chats.updateMessage(chats.currentId, asking.message.id, { dismissed: true })}
              />
            )}
            {/* A folder Lambek may not work in yet: asked for, for good, or not given (nothing is read then) */}
            {view === "chat" && granting && !waiting && !busy && (
              <Choice
                key={`access-${granting.message.id}`}
                question={
                  granting.folders.length === 1
                    ? t("Let Lambek work in {0} and everything it holds?", granting.folders[0])
                    : t("Let Lambek work in these folders and everything they hold?")
                }
                lines={granting.folders.length === 1 ? [] : granting.folders}
                choices={[granting.folders.length === 1 ? t("Always for this folder") : t("Always for these folders"), t("No")]}
                onPick={(index) =>
                  index === 0
                    ? grant(granting)
                    : chats.updateMessage(chats.currentId, granting.message.id, { dismissed: true, note: t("No access given: nothing was read or changed.") })
                }
                onCancel={() => chats.updateMessage(chats.currentId, granting.message.id, { dismissed: true, note: t("No access given: nothing was read or changed.") })}
              />
            )}
            {view === "chat" && waiting && !busy && (
              <Decision
                key={waiting.id}
                simulation={waiting.simulation}
                onRun={(code) => run(chats.currentId, waiting.id, waiting.plan, waiting.simulation, code ?? undefined)}
                onCancel={() => chats.updateMessage(chats.currentId, waiting.id, { cancelled: true, note: t("Cancelled: nothing was changed.") })}
              />
            )}
            {composerFor(true)}
          </footer>
        ) : (
          <span />
        )}
      </main>

      {dialog === "about" && (
        <Dialog title={t("About Lambek")} onClose={() => setDialog(null)}>
          <div className="about">
            <h2 className="about-name">Lambek</h2>
            <p className="about-version">
              {t("Version {0} (engine {1})", appVersion, engine?.version ?? t("not started"))}
            </p>
            <button className="button about-button" onClick={() => openUrl(`https://github.com/${REPOSITORY}/issues`)}>
              {t("Report a problem")}
            </button>
          </div>
        </Dialog>
      )}

      {update && (
        <Dialog title={t("Updates")} onClose={() => setUpdate(null)}>
          <div className="update">
            {update.state === "checking" && <p>{t("Checking GitHub for a newer version…")}</p>}
            {update.state === "current" && <p>Lambek {appVersion} {t("is up to date.")}</p>}
            {update.state === "none" && <p>{t("No release is published yet. You have Lambek")} {appVersion}.</p>}
            {update.state === "error" && <p>{t("Could not reach GitHub:")} {update.message}</p>}
            {update.state === "newer" && (
              <>
                <p>
                  Lambek {update.latest} {t("is available. You have")} {appVersion}.
                </p>
                <button className="button primary" onClick={() => openUrl(update.url)}>
                  {t("Open the download page")}
                </button>
              </>
            )}
            <p className="update-source">{t("Source: github.com/")}{REPOSITORY}</p>
          </div>
        </Dialog>
      )}

      {dialog === "keys" && (
        <Dialog title={t("Keyboard shortcuts")} onClose={() => setDialog(null)}>
          <dl className="facts keys">
            {SHORTCUTS.map(([keys, action]) => (
              <Fragment key={keys}>
                <dt>
                  <kbd>{keyLabel(keys)}</kbd>
                </dt>
                <dd>{action}</dd>
              </Fragment>
            ))}
          </dl>
        </Dialog>
      )}

      <Toast />
      {textMenu && <PointMenu at={textMenu.at} items={textMenu.items} onClose={() => setTextMenu(null)} />}

      {dragging && (
        <div className="drop">
          <Upload size={18} />
          <span>{t("Drop files here")}</span>
        </div>
      )}
    </div>
  );
}

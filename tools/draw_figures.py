"""Draws the figures of the README from the files of Lambek: its models, bench/results.json and bench/times.json.

Needs Python 3.10 or later with numpy and matplotlib. From the folder of the repository:

    python tools/draw_figures.py

Writes docs/images/infrastructure.svg, reading.svg, results.svg and parameters.svg.
"""
import gzip
import json
import struct
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
from matplotlib.patches import Arc, FancyArrowPatch, Rectangle

ROOT = Path(__file__).resolve().parent.parent
FORMS = ROOT / "engine" / "Lambek" / "Data" / "Forms"
IMAGES = ROOT / "docs" / "images"
BLUE, RED, GREEN = "#1f5fa8", "#cc5533", "#228833"
LANGUAGES = {
    "de": ("German", "#4477aa"), "en": ("English", "#66ccee"), "es": ("Spanish", "#cc3311"), "fr": ("French", "#228833"),
    "it": ("Italian", "#ccbb44"), "nl": ("Dutch", "#aa3377"), "pt": ("Portuguese", "#888888"),
}
# STIX comes with matplotlib, so the figures are the same on every machine
plt.rcParams.update({
    "font.family": "STIXGeneral", "mathtext.fontset": "stix", "font.size": 11, "axes.titlesize": 12.5, "axes.titleweight": "bold",
    "axes.labelsize": 11.5, "xtick.labelsize": 10, "ytick.labelsize": 10, "legend.fontsize": 9.5, "axes.linewidth": 0.8,
    "savefig.facecolor": "white", "svg.fonttype": "path", "svg.hashsalt": "lambek",
})


def save(figure, name):
    IMAGES.mkdir(parents=True, exist_ok=True)
    figure.savefig(IMAGES / f"{name}.svg", bbox_inches="tight", pad_inches=0.12, metadata={"Date": None})
    plt.close(figure)


def open_sides(*axes):
    for axis in axes:
        axis.spines[["top", "right"]].set_visible(False)


# ---------------------------------------------------------------- the servers Lambek works on

def draw_infrastructure():
    figure, axis = plt.subplots(figsize=(10.4, 3.9))
    axis.set(xlim=(0, 104), ylim=(0, 39))
    axis.axis("off")
    boxes = [
        (1, 9, 32, 21, "Management PC", ["Windows 11, PowerShell 7.6", "Lambek and its app", "Inventory of the servers", "Audit log of all servers"], "black"),
        (69, 21.5, 34, 16.5, "WIN01, Windows", ["JEA endpoint \u201cLambek\u201d", "Virtual account", r"Only C:\LambekLab"], BLUE),
        (69, 1, 34, 16.5, "LNX01, Kali Linux (WSL2)", ["ForceCommand, one script", "User \u201clambek\u201d", "Only /srv/lambek-lab"], RED),
    ]
    for x, y, width, height, title, lines, color in boxes:
        axis.add_patch(Rectangle((x, y), width, height, fill=False, ec=color, lw=1.3))
        axis.plot([x, x + width], [y + height - 4.9] * 2, color=color, lw=0.8)
        axis.text(x + width / 2, y + height - 2.6, title, ha="center", va="center", fontsize=12, weight="bold", color=color)
        for row, line in enumerate(lines):
            axis.text(x + width / 2, y + height - 7.6 - 3.6 * row, line, ha="center", va="center", fontsize=11)
    for start, end, color, over, under, height in (((33, 23), (69, 29.7), BLUE, "WinRM, port 5985", "Windows sign-in", 26.4), ((33, 16), (69, 9.3), RED, "SSH, port 2222", "ed25519 key", 12.7)):
        axis.add_patch(FancyArrowPatch(start, end, arrowstyle="-|>", mutation_scale=14, color=color, lw=1.6, shrinkA=0, shrinkB=0))
        turn = 10.5 if end[1] > start[1] else -10.5
        axis.text(51, height + 2.1, over, ha="center", va="center", fontsize=11, color=color, rotation=turn)
        axis.text(51, height - 2.1, under, ha="center", va="center", fontsize=11, style="italic", color=color, rotation=turn)
    save(figure, "infrastructure")


# ---------------------------------------------------------------- how a sentence is read

# A real reading: the types New-LambekPlan gives this request, and the words that carry them
REQUEST = [("delete", 2), ("the", 2), (".log files", 1), ("older", 3), ("than", 2), ("30 days", 1), ("in", 3), (r"D:\Logs", 1)]
TYPES = "s o^l o o^l o o^r o c^l c t^l t o^r o d^l d".split()


def reduce(types):
    """The fewest types left over in every piece of the sentence, and the pairs that cancel (Invoke-LambekReduction)."""
    parsed = [(t.partition("^")[0], {"": 0, "l": -1, "r": 1}[t.partition("^")[2]]) for t in types]
    size = len(parsed)
    left, chosen = np.zeros((size, size), int), -np.ones((size, size), int)

    def rest(i, j):
        return 0 if i > j else left[i, j]

    for length in range(1, size + 1):
        for i in range(size - length + 1):
            j = i + length - 1
            best, choice = 1 + rest(i + 1, j), -1
            for m in range(i + 1, j + 1):
                cancels = parsed[i][0] == parsed[m][0] and parsed[m][1] == parsed[i][1] + 1
                if cancels and rest(i + 1, m - 1) == 0 and rest(m + 1, j) < best:
                    best, choice = rest(m + 1, j), m
            left[i, j], chosen[i, j] = best, choice
    pairs, todo = [], [(0, size - 1)]
    while todo:
        i, j = todo.pop()
        if i > j:
            continue
        m = chosen[i, j]
        if m < 0:
            todo.append((i + 1, j))
        else:
            pairs.append((i, m))
            todo += [(i + 1, m - 1), (m + 1, j)]
    return left, pairs


def draw_reading():
    left, pairs = reduce(TYPES)
    size = len(TYPES)
    labels = ["$" + t.replace("^l", "^{l}").replace("^r", "^{r}") + "$" for t in TYPES]
    figure, (a, b) = plt.subplots(1, 2, figsize=(13.4, 4.5), gridspec_kw={"width_ratios": [1.7, 1], "wspace": 0.14})
    a.set_title("(a) Pairs of types that cancel")
    a.set(xlim=(-0.7, size - 0.3), ylim=(-1.75, 4.7))
    a.axis("off")
    for i, j in pairs:
        a.add_patch(Arc(((i + j) / 2, 0.42), j - i, min(1 + (j - i) * 0.78, 7.6), theta1=0, theta2=180, lw=1.9, color="#cc3311" if j - i > 3 else BLUE))
    for i, label in enumerate(labels):
        a.text(i, 0, label, ha="center", va="center", fontsize=17, color=GREEN if i == 0 else "black")
    at = 0
    for word, count in REQUEST:
        a.plot([at - 0.3, at + count - 0.7], [-0.5, -0.5], color="#999999", lw=1)
        a.text(at + (count - 1) / 2, -0.95, word, ha="center", va="center", fontsize=11.5, style="italic")
        at += count
    a.annotate("left over: a sentence", xy=(0, 0.45), xytext=(-0.6, 2.6), color=GREEN, arrowprops={"arrowstyle": "->", "color": GREEN})

    shown = np.ma.array(left, mask=np.tril(np.ones((size, size)), -1).astype(bool))
    image = b.imshow(shown, cmap="RdYlBu_r", vmin=0, vmax=left.max())
    b.set_title("(b) Chart of the reading")
    b.set_xticks(range(size), labels)
    b.set_yticks(range(size), labels)
    b.tick_params(length=0)
    b.set(xlabel="Last type of the piece", ylabel="First type of the piece")
    for i, j in pairs:
        b.plot(j, i, "o", color="white", ms=4.5, mec="black", mew=0.7)
    b.add_patch(Rectangle((size - 1.5, -0.5), 1, 1, fill=False, ec="black", lw=1.8))
    b.annotate("whole sentence:\none type left", xy=(size - 1.3, 0.5), xytext=(1.2, 11.8), fontsize=10, arrowprops={"arrowstyle": "->", "lw": 0.9})
    figure.colorbar(image, ax=b, fraction=0.046, pad=0.03, ticks=range(left.max() + 1)).set_label("Types left over")
    save(figure, "reading")


# ---------------------------------------------------------------- what the benchmarks say

def interval(right, cases):
    """How far below and above the rate the true one may lie, 95 % sure (Wilson), in percent."""
    z, rate = 1.96, right / cases
    base = 1 + z * z / cases
    middle = (rate + z * z / 2 / cases) / base
    half = z * np.sqrt(rate * (1 - rate) / cases + z * z / 4 / cases / cases) / base
    return max(0, 100 * (rate - middle + half)), max(0, 100 * (middle + half - rate))


def draw_results():
    results = json.loads((ROOT / "bench" / "results.json").read_text(encoding="utf-8"))["Rows"]
    figure, (a, b) = plt.subplots(1, 2, figsize=(12.4, 4.2), gridspec_kw={"width_ratios": [1.18, 1], "wspace": 0.2})
    names = []
    for place, row in enumerate(results):
        for kind, shift, color, mark, label in (("Do", -0.14, BLUE, "o", "Must act or answer"), ("Refuse", 0.14, RED, "s", "Must leave alone")):
            if not row[kind]:
                continue
            rate = 100 * row[kind]["Right"] / row[kind]["Cases"]
            below, above = interval(row[kind]["Right"], row[kind]["Cases"])
            a.errorbar(place + shift, rate, yerr=[[below], [above]], fmt=mark, color=color, ms=8, capsize=4, lw=1.5, label=label if place == 0 else None)
            a.text(place + shift * 1.65, rate, f"{rate:.1f}", ha="left" if shift > 0 else "right", va="center", fontsize=9.5, color=color)
        counts = " + ".join(str(row[kind]["Cases"]) for kind in ("Do", "Refuse") if row[kind])
        first, _, second = row["Name"].partition(" ")
        names.append(f"{first}\n{second}\n$n$ = {counts}")
    a.set_xticks(range(len(results)), names)
    a.set(xlim=(-0.6, len(results) - 0.4), ylim=(-4, 106), ylabel="Handled right (%)")
    a.set_title("(a) Results by benchmark")
    a.grid(axis="y", color="#dddddd", lw=0.6)
    a.set_axisbelow(True)
    a.legend(loc="center right", bbox_to_anchor=(1, 0.55))

    words, seconds, spread = [], [], np.random.RandomState(0)
    for one, color in zip(json.loads((ROOT / "bench" / "times.json").read_text(encoding="utf-8"))["Sets"], (GREEN, BLUE, RED)):
        points = np.array(one["Points"], float)
        words.append(points[:, 0])
        seconds.append(points[:, 1] / 1000)
        b.scatter(points[:, 0] + spread.uniform(-0.25, 0.25, len(points)), points[:, 1] / 1000, s=15, color=color, alpha=0.5, lw=0, label=one["Name"])
    words, seconds = np.concatenate(words), np.log10(np.concatenate(seconds))
    line = np.linspace(words.min(), words.max(), 50)
    b.plot(line, 10 ** np.polyval(np.polyfit(words, seconds, 1), line), "k--", lw=1.8, label=f"$r$ = {np.corrcoef(words, seconds)[0, 1]:.2f}")
    b.set_yscale("log")
    b.set_yticks([0.1, 0.3, 1, 3, 10], ["0.1", "0.3", "1", "3", "10"])
    b.minorticks_off()
    b.set(xlabel="Words in the sentence", ylabel="Time to read it (s)")
    b.set_title("(b) Reading time")
    b.legend(loc="lower right", fontsize=9)
    open_sides(b)
    save(figure, "results")


# ---------------------------------------------------------------- what is inside the parameters

class Reader:
    """Reads what a .NET BinaryWriter wrote (LambekForms.Save)."""

    def __init__(self, path):
        self.data, self.at = gzip.open(path).read(), 0

    def number(self, form):
        value = struct.unpack_from(form, self.data, self.at)[0]
        self.at += struct.calcsize(form)
        return value

    def count(self):
        return self.number("<i")

    def text(self):
        size = shift = 0
        while True:
            byte = self.data[self.at]
            self.at += 1
            size |= (byte & 127) << shift
            shift += 7
            if byte < 128:
                break
        self.at += size
        return self.data[self.at - size:self.at].decode("utf-8")

    def texts(self, each=1):
        for _ in range(self.count() * each):
            self.text()

    def perceptron(self):
        step = self.number("<q")
        classes = [self.text() for _ in range(self.count())]
        clues, owners, weights = [], [], []
        for clue in range(self.count()):
            self.text()
            size = self.count()
            block = np.frombuffer(self.data, dtype=[("class", "<i4"), ("weight", "<i8")], count=size, offset=self.at)
            self.at += 12 * size
            clues.append(np.full(size, clue))
            owners.append(block["class"])
            weights.append(block["weight"])
        return classes, np.concatenate(clues), np.concatenate(owners), np.concatenate(weights) / step


def read_weights(language):
    """The weights of the two models of a language: what a word is, and its dictionary form."""
    file = Reader(FORMS / f"{language}.forms.gz")
    file.text()
    file.text()
    file.texts(2)  # contractions
    for _ in range(4):  # what is cut before and after a word, the words seen, their lemmas
        file.texts()
    file.texts(2)  # verbs
    file.texts()  # common words
    for _ in range(file.count()):  # the tags of each word
        file.text()
        file.texts()
    file.texts(4)  # rare words
    for _ in range(file.count()):  # paradigms
        file.text()
        for _ in range(file.count()):
            file.text()
            file.count()
    tagger, lemmatiser = file.perceptron(), file.perceptron()
    assert file.at == len(file.data), f"{language}: the model was not read to its end"
    return tagger, lemmatiser


def draw_parameters():
    figure, (a, b, c) = plt.subplots(1, 3, figsize=(15, 4.1), gridspec_kw={"width_ratios": [1, 1.15, 1.02], "wspace": 0.56})
    grid, curves, english = np.linspace(0, 1, 201), [], None
    for language, (name, color) in LANGUAGES.items():
        tagger, lemmatiser = read_weights(language)
        if language == "en":
            english = tagger
        sizes = np.sort(np.abs(np.concatenate([tagger[3], lemmatiser[3]])))[::-1]
        curve = 100 * np.interp(grid, np.arange(1, len(sizes) + 1) / len(sizes), np.cumsum(sizes) / sizes.sum())
        curve[0] = 0
        curves.append(curve)
        a.plot(100 * grid, curve, color=color, lw=1.1, alpha=0.8, label=name)
        print(f"{name}: {len(sizes):,} weights")
    curves = np.array(curves)
    mean = curves.mean(0)
    a.fill_between(100 * grid, curves.min(0), curves.max(0), color="#bbbbbb", alpha=0.4, lw=0)
    a.plot(100 * grid, mean, color="black", lw=2.4, label="Mean")
    a.plot([0, 100], [0, 100], ":", color="#777777", lw=1.2)
    a.text(60, 53, "all weights equal", fontsize=9, style="italic", color="#555555", rotation=49, ha="center", va="center")
    tenth = mean[20]
    a.plot([10, 10, 0], [0, tenth, tenth], "--", color="#cc3311", lw=1)
    a.plot(10, tenth, "o", color="#cc3311", ms=5, zorder=5)
    a.annotate(f"10% of the weights\ncarry {tenth:.0f}%", xy=(10, tenth), xytext=(19, 4), fontsize=9.5, color="#cc3311", arrowprops={"arrowstyle": "->", "color": "#cc3311", "lw": 0.9})
    a.set(xlim=(0, 100), ylim=(0, 101), xlabel="Weights, the largest first (%)", ylabel="Share of the total weight (%)")
    a.set_title("(a) Where the weight lies")
    a.legend(fontsize=8.3, loc="lower right", handlelength=1.3, borderpad=0.3, labelspacing=0.25)
    open_sides(a)

    classes, clues, owners, weights = english
    kinds = [name.split("|")[0] for name in classes]
    order = [k for k in "NOUN PROPN ADJ NUM VERB AUX ADV ADP SCONJ PART CCONJ DET PRON INTJ PUNCT SYM X".split() if k in kinds]
    table = np.zeros((len(order), clues.max() + 1))
    np.add.at(table, (np.array([order.index(k) for k in kinds])[owners], clues), weights)
    table /= np.linalg.norm(table, axis=1, keepdims=True)
    image = b.imshow(table @ table.T, cmap="RdYlBu_r", vmin=-0.3, vmax=0.3)
    names = [k.lower() for k in order]
    b.set_xticks(range(len(order)), names, rotation=90, fontsize=9)
    b.set_yticks(range(len(order)), names, fontsize=9)
    b.tick_params(length=2)
    b.set_title("(b) Similarity of the word classes")
    figure.colorbar(image, ax=b, fraction=0.046, pad=0.03, extend="both").set_label("Cosine of their weights")

    rows = json.loads((ROOT / "bench" / "results.json").read_text(encoding="utf-8"))["Languages"][::-1]
    for place, row in enumerate(rows):
        points = sorted([(100 * row["PartOfSpeech"], BLUE), (100 * row["Lemma"], RED)])
        c.plot([points[0][0], points[1][0]], [place, place], color="#bbbbbb", lw=2.6, zorder=1)
        for (value, color), shift, side in zip(points, (-0.55, 0.55), ("right", "left")):
            c.plot(value, place, "o", color=color, ms=8.5, zorder=2)
            c.text(value + shift, place, f"{value:.1f}", ha=side, va="center", fontsize=9.5, color=color)
    c.plot([], [], "o", color=BLUE, label="Part of speech")
    c.plot([], [], "o", color=RED, label="Dictionary form")
    c.set_yticks(range(len(rows)), [row["Language"] for row in rows])
    c.set(xlim=(83.5, 101), ylim=(-0.7, len(rows) + 0.35), xlabel="Words read right on unseen texts (%)")
    c.set_title("(c) Accuracy by language")
    c.legend(loc="upper left", ncol=2, frameon=False, columnspacing=1, handletextpad=0.2)
    open_sides(c)
    save(figure, "parameters")


if __name__ == "__main__":
    draw_infrastructure()
    draw_reading()
    draw_results()
    draw_parameters()

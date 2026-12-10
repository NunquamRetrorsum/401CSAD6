#!/usr/bin/env python3
"""Будує осцилограми (PNG) з build/spi_master.vcd. Спершу запустіть sim.sh."""
from pathlib import Path
import re
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = Path(__file__).resolve().parent.parent
VCD = ROOT / "build/spi_master.vcd"
OUT = ROOT / "docs"
STATES = {0: "IDLE", 1: "TRANSFER", 2: "DONE"}


def read_vcd(path):
    """Повертає {повне ім'я: [(час у нс, значення-рядок), ...]}."""
    ids, data, scope, t = {}, {}, [], 0
    for line in path.read_text().splitlines():
        line = line.strip()
        if line.startswith("$scope"):
            scope.append(line.split()[2])
        elif line.startswith("$upscope"):
            scope.pop()
        elif line.startswith("$var"):
            _, _, _, ident, name = line.split()[:5]
            ids.setdefault(ident, []).append(".".join(scope[1:] + [name]))
        elif re.match(r"#\d+$", line):
            t = int(line[1:]) / 1000        # пс -> нс
        elif line.startswith("b"):
            v, ident = line[1:].split()
            data.setdefault(ident, []).append((t, v))
        elif line and line[0] in "01xz" and line[1:] in ids:
            data.setdefault(line[1:], []).append((t, line[0]))
    return {n: data.get(i, []) for i, names in ids.items() for n in names}


def segments(sig, t0, t1):
    """Відрізки (початок, кінець, значення) у вікні [t0, t1] без повторів."""
    out = []
    for i, (t, v) in enumerate(sig):
        end = sig[i + 1][0] if i + 1 < len(sig) else t1
        a, b = max(t, t0), min(end, t1)
        if a >= b:
            continue
        if out and out[-1][2] == v:
            out[-1] = (out[-1][0], b, v)
        else:
            out.append((a, b, v))
    return out


def label(name, v):
    if set(v) - {"0", "1"}:
        return v
    return STATES.get(int(v, 2), "?") if name.endswith("state") else f"0x{int(v, 2):02X}"


def draw(sigs, rows, t0, t1, title, fname, marks=False):
    fig, ax = plt.subplots(figsize=(14, 0.48 * len(rows) + 1.1))
    us = lambda t: t / 1000
    for k, name in enumerate(rows):
        y, h = -k, 0.62
        segs = segments(sigs[name], t0, t1)
        bus = name.endswith("state") or any(len(v) > 1 for _, _, v in segs) \
            or name in BUSES
        if bus:
            for a, b, v in segs:
                ax.fill_between([us(a), us(b)], y, y + h, facecolor="#e8eef7",
                                edgecolor="#1f4e8c", lw=1)
                if (b - a) > (t1 - t0) * 0.03:
                    ax.text(us((a + b) / 2), y + h / 2, label(name, v),
                            ha="center", va="center", fontsize=9)
        else:
            xs, ys = [], []
            for a, b, v in segs:
                lvl = {"0": 0, "1": h}.get(v, h / 2)
                if v in "xz":
                    ax.plot([us(a), us(b)], [y + h / 2] * 2, color="#c77700", lw=1.4)
                xs += [us(a), us(b)]
                ys += [y + lvl] * 2
            ax.plot(xs, ys, color="#1a7f37", lw=1.2, zorder=1)
    if marks:   # моменти читання: наростання SCK
        prev, n = "0", 0
        for t, v in sigs["sck"]:
            if v == "1" and prev == "0" and t0 <= t <= t1:
                ax.axvline(us(t), color="#b02a37", lw=0.7, ls=":")
                ax.text(us(t), 0.8, f"b{7 - n % 8}", color="#b02a37", fontsize=9, ha="center")
                n += 1
            prev = v
    ax.set_yticks([-k + 0.31 for k in range(len(rows))])
    ax.set_yticklabels([r.split(".")[-1] for r in rows], family="monospace", fontsize=10)
    ax.set_xlim(us(t0), us(t1))
    ax.set_ylim(-len(rows) + 0.75, 1.15)
    ax.set_xlabel("Час, мкс")
    ax.set_title(title, fontsize=12)
    ax.grid(axis="x", alpha=0.3)
    for s in ("top", "right", "left"):
        ax.spines[s].set_visible(False)
    ax.tick_params(axis="y", length=0)
    fig.tight_layout()
    fig.savefig(OUT / fname, dpi=150)
    plt.close(fig)


BUSES = {"tx_data", "rx_data", "slave_tx", "slave_rx"}

if __name__ == "__main__":
    s = read_vcd(VCD)
    OUT.mkdir(exist_ok=True)
    falls = [t for (t, v) in s["ss_n"] if v == "0"]
    f0 = falls[0]
    common = ["ss_n", "sck", "mosi", "miso"]
    draw(s, ["rst", "start", "tx_data"] + common +
         ["slave_tx", "slave_rx", "rx_data", "rx_valid", "busy", "done"],
         0, falls[4] - 300, "Чотири обміни SPI: 0x55/0xA3, 0xA3/0x55, 0x00/0xFF, 0xFF/0x00",
         "wave-overview.png")
    draw(s, ["dut.u_tx.state", "start"] + common +
         ["slave_rx", "rx_data", "rx_valid", "busy", "done"],
         f0 - 130, f0 + 9055, "Один кадр: Tx = 0x55 (MOSI), Rx = 0xA3 (MISO); b7..b0 - моменти читання",
         "wave-frame.png", marks=True)
    draw(s, ["clk", "rst", "start", "dut.u_tx.state"] + common,
         0, f0 + 1100, "Скидання і початок кадру: clk 50 МГц, SCK 1 МГц",
         "wave-start.png")

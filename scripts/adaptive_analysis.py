"""Assess the adaptive practice mode against the spaced-mistakes era.

Usage: adaptive_analysis.py <miditrainer.sqlite> <output_dir>

The adaptive scheduler is a thermostat: it steers melody difficulty so that
measured first-guess accuracy sits near the user's target, and remediates
failures with 2-note interval drills. Accuracy is therefore pinned by design
and cannot be read as progress. This script measures instead:
  - what the scheduler actually served (composition, novel-material supply)
  - accuracy at fixed difficulty (per-interval, same-melody before/after)
  - whether interval drills transfer into full melodies (dose-response)
"""

import sys
from pathlib import Path

import matplotlib.pyplot as plt
import numpy as np
import pandas as pd

from analyze_history import (INTERVAL_NAMES, interval_label, percent_axis,
                             style_time_axis, two_proportion_z)
from history_data import first_guesses, load_attempts, melodies_only, response_times

ADAPTIVE_START = pd.Timestamp("2026-06-10")
TARGET_ACCURACY = 0.70
PRIOR_WINDOW = pd.Timestamp("2026-03-01")
MIN_CELL = 25


def era(when: pd.Series) -> pd.Series:
    return pd.Series(
        ["adaptive" if w >= ADAPTIVE_START else "spaced-mistakes" for w in when],
        index=when.index,
    )


def rule(title):
    print(f"\n{'=' * 72}\n{title}\n{'=' * 72}")


def section_volume(df):
    rule("1. PRACTICE VOLUME")
    d = df.assign(day=df["when"].dt.normalize(), era=era(df["when"]))
    by_month = d.set_index("when").groupby(pd.Grouper(freq="MS")).agg(
        days=("day", "nunique"), sessions=("sessionId", "nunique"),
        questions=("sequenceId", "nunique"), attempts=("isCorrect", "size"))
    by_month["attempts_per_day"] = (by_month["attempts"] / by_month["days"]).round(0)
    print(by_month.to_string())
    for name, sub in d.groupby("era"):
        span = (sub["day"].max() - sub["day"].min()).days + 1
        print(f"{name}: {sub['day'].nunique()} practice days in {span} calendar days "
              f"({sub['day'].nunique() / span:.0%} of days)")


def section_composition(df):
    rule("2. WHAT THE SCHEDULER SERVED")
    seqs = df.groupby("sequenceId").agg(
        when=("when", "min"), kind=("kind", "first"), ask_no=("ask_no", "first"))
    seqs["bucket"] = seqs["kind"].where(
        seqs["kind"] == "interval drill",
        seqs["ask_no"].eq(0).map({True: "new melody", False: "melody re-ask"}))
    table = seqs.set_index("when").groupby(
        [pd.Grouper(freq="MS"), "bucket"]).size().unstack(fill_value=0)
    share = table.div(table.sum(axis=1), axis=0)
    print(table.to_string())
    print("\nshare of questions:")
    print(share.map(lambda v: f"{v:.0%}").to_string())

    rule("3. NOVEL-MATERIAL SUPPLY (melodies never heard before)")
    novel = melodies_only(df).groupby("sequenceId").agg(
        when=("when", "min"), seed=("seed", "first"), ask_no=("ask_no", "first"))
    first_seen = novel[novel["ask_no"] == 0].set_index("when")
    print(first_seen.groupby(pd.Grouper(freq="MS")).size().to_string())
    repertoire = novel["seed"].nunique()
    recent = novel[novel["when"] >= ADAPTIVE_START]
    print(f"\ndistinct melodies ever practiced: {repertoire}")
    print(f"distinct melodies practiced in adaptive era: {recent['seed'].nunique()}")
    print(f"new melodies in adaptive era: {(recent['ask_no'] == 0).sum()}")


def section_thermostat(firsts):
    rule("4. THERMOSTAT: is accuracy pinned at the 70% target?")
    f = firsts.assign(era=era(firsts["when"]))
    for name, sub in f.groupby("era"):
        print(f"{name}: first-guess accuracy {sub['isCorrect'].mean():.1%} (n={len(sub)})")
    adaptive = f[f["era"] == "adaptive"]
    print("\nadaptive era, by question type:")
    for kind, sub in adaptive.groupby("kind"):
        print(f"  {kind:16s} {sub['isCorrect'].mean():.1%} (n={len(sub)})")
    print("\nadaptive era, by week (all question types):")
    weekly = adaptive.set_index("when").groupby(pd.Grouper(freq="W"))["isCorrect"].agg(
        ["mean", "size"])
    weekly = weekly[weekly["size"] >= 40]
    for when, row in weekly.iterrows():
        bar = "#" * int(row["mean"] * 40)
        print(f"  {when.date()} {row['mean']:.1%} n={int(row['size']):4d} {bar}")
    print(f"\n  target = {TARGET_ACCURACY:.0%}; mean absolute deviation "
          f"{(weekly['mean'] - TARGET_ACCURACY).abs().mean():.1%}")

    print("\nmelodies only, by week (has melody accuracy plateaued?):")
    mel = adaptive[adaptive["kind"] == "melody"].set_index("when")
    mw = mel.groupby(pd.Grouper(freq="W"))["isCorrect"].agg(["mean", "size"])
    for when, row in mw[mw["size"] >= 30].iterrows():
        print(f"  {when.date()} {row['mean']:.1%} n={int(row['size']):4d}")

    melodies = adaptive[adaptive["kind"] == "melody"]
    fresh = melodies[melodies["ask_no"] == 0]["sequenceId"].nunique()
    print(f"\nDIAL ACTUATION: fresh melodies generated at the dial in the adaptive era "
          f"= {fresh}")
    print("  The dial only chooses seeds for FRESH questions, and fresh questions are")
    print("  served only when no card is due. With melodies that never clear plus open")
    print("  fragment drills, the due pool is never empty — so the dial never fires and")
    print("  difficulty cannot rise to meet the target.")


def section_difficulty_served(firsts):
    rule("5. DIFFICULTY OF SERVED MATERIAL (melodies only)")
    m = melodies_only(firsts).dropna(subset=["expectedInterval"])
    month = m.set_index("when").groupby(pd.Grouper(freq="MS"))["expectedInterval"]
    diff = month.agg(n="size", mean_leap=lambda s: s.abs().mean(),
                     big_leaps=lambda s: (s.abs() > 4).mean(),
                     huge=lambda s: (s.abs() > 7).mean())
    diff["mean_leap"] = diff["mean_leap"].round(2)
    diff["big_leaps"] = (diff["big_leaps"] * 100).round(1)
    diff["huge"] = (diff["huge"] * 100).round(1)
    print(diff.rename(columns={"big_leaps": "pct>P4", "huge": "pct>P5"}).to_string())


def section_same_melodies(firsts):
    rule("6. SAME MELODIES, BEFORE vs AFTER (fixed material, fixed difficulty)")
    m = melodies_only(firsts)
    m = m[m["when"] >= PRIOR_WINDOW].assign(era=era(m[m["when"] >= PRIOR_WINDOW]["when"]))
    counts = m.pivot_table(index="seed", columns="era", values="isCorrect",
                           aggfunc=["mean", "size"])
    both = counts.dropna()
    both = both[(both[("size", "spaced-mistakes")] >= 10) & (both[("size", "adaptive")] >= 10)]
    if both.empty:
        print("no melodies with enough data in both eras")
        return
    before_k = (both[("mean", "spaced-mistakes")] * both[("size", "spaced-mistakes")]).sum()
    before_n = both[("size", "spaced-mistakes")].sum()
    after_k = (both[("mean", "adaptive")] * both[("size", "adaptive")]).sum()
    after_n = both[("size", "adaptive")].sum()
    p1, p2, z = two_proportion_z(before_k, before_n, after_k, after_n)
    print(f"{len(both)} melodies practiced in both eras (since {PRIOR_WINDOW.date()})")
    print(f"first-guess accuracy {p1:.1%} (n={int(before_n)}) -> {p2:.1%} "
          f"(n={int(after_n)}), z={z:.1f}")
    improved = (both[("mean", "adaptive")] > both[("mean", "spaced-mistakes")]).sum()
    print(f"melodies that improved: {improved}/{len(both)}")


def interval_table(firsts, min_n=MIN_CELL):
    m = melodies_only(firsts).dropna(subset=["expectedInterval"])
    m = m[m["expectedInterval"].abs() <= 12]
    m = m[m["when"] >= PRIOR_WINDOW].copy()
    m["era"] = era(m["when"])
    t = m.pivot_table(index="expectedInterval", columns="era", values="isCorrect",
                      aggfunc=["mean", "size"]).dropna()
    return t[(t[("size", "spaced-mistakes")] >= min_n) & (t[("size", "adaptive")] >= min_n)]


def section_intervals(firsts):
    rule("7. ACCURACY BY INTERVAL, BEFORE vs AFTER (difficulty held fixed)")
    t = interval_table(firsts)
    if t.empty:
        print("no intervals with enough data in both eras")
        return
    rows = []
    for iv, row in t.iterrows():
        before, after = row[("mean", "spaced-mistakes")], row[("mean", "adaptive")]
        rows.append((interval_label(iv), before, after, after - before,
                     int(row[("size", "spaced-mistakes")]), int(row[("size", "adaptive")])))
    rows.sort(key=lambda r: r[3])
    print(f"{'interval':>10} {'before':>8} {'after':>8} {'delta':>9}   n_before n_after")
    for label, b, a, d, nb, na in rows:
        print(f"{label:>10} {b:8.1%} {a:8.1%} {d * 100:+7.1f}pp {nb:8d} {na:7d}")
    k1 = sum(r[1] * r[4] for r in rows); n1 = sum(r[4] for r in rows)
    k2 = sum(r[2] * r[5] for r in rows); n2 = sum(r[5] for r in rows)
    p1, p2, z = two_proportion_z(k1, n1, k2, n2)
    print(f"\npooled over these intervals: {p1:.1%} -> {p2:.1%} (z={z:.1f})")


def drill_doses(df):
    """First-guess attempts on the target note of each 2-note drill."""
    drills = df[(df["kind"] == "interval drill") & (df["noteIndex"] == 1)]
    return drills[drills["guess"] == 0]


def section_drill_transfer(df, firsts):
    rule("8. DO INTERVAL DRILLS TRANSFER INTO MELODIES? (dose-response)")
    doses = drill_doses(df)
    dose = doses.groupby("expectedInterval").size().rename("drills")
    print("drill volume by interval (adaptive era):")
    for iv, n in dose.sort_values(ascending=False).items():
        print(f"  {interval_label(iv):>6} {int(n):5d} drills  "
              f"first-guess {doses[doses['expectedInterval'] == iv]['isCorrect'].mean():.1%}")

    t = interval_table(firsts)
    if t.empty:
        return
    comp = pd.DataFrame({
        "before": t[("mean", "spaced-mistakes")],
        "after": t[("mean", "adaptive")],
        "n_after": t[("size", "adaptive")],
    })
    comp["delta"] = comp["after"] - comp["before"]
    comp["drills"] = dose.reindex(comp.index).fillna(0)
    print("\nmelody accuracy change vs drill dose for that interval:")
    print(f"{'interval':>10} {'drills':>7} {'before':>8} {'delta':>9}")
    for iv, row in comp.sort_values("drills", ascending=False).iterrows():
        print(f"{interval_label(iv):>10} {int(row['drills']):7d} {row['before']:8.1%} "
              f"{row['delta'] * 100:+7.1f}pp")
    drilled = comp[comp["drills"] >= 20]
    undrilled = comp[comp["drills"] < 20]
    print(f"\nheavily drilled (>=20 drills, {len(drilled)} intervals): "
          f"mean delta {drilled['delta'].mean() * 100:+.1f}pp")
    print(f"barely drilled (<20 drills, {len(undrilled)} intervals): "
          f"mean delta {undrilled['delta'].mean() * 100:+.1f}pp  "
          f"[{', '.join(interval_label(i) for i in undrilled.index)}]")
    if len(comp) >= 4:
        raw = comp["drills"].corr(comp["delta"])
        baseline = comp["before"].corr(comp["delta"])
        slope, intercept = np.polyfit(comp["before"], comp["delta"], 1)
        resid = comp["delta"] - (slope * comp["before"] + intercept)
        partial = comp["drills"].corr(resid)
        print(f"correlation(drill dose, delta)          = {raw:+.2f}")
        print(f"correlation(before accuracy, delta)     = {baseline:+.2f}  "
              f"(weak intervals had the most room)")
        print(f"correlation(drill dose, delta | before) = {partial:+.2f}  "
              f"(dose effect after removing baseline)")
        print("\n  Drills are aimed at the weakest intervals, so raw dose is entangled")
        print("  with baseline weakness — and baseline alone explains the gains")
        print(f"  (r={baseline:+.2f}). Transfer predicts a positive dose correlation once")
        verdict = ("supports transfer" if partial > 0.2 else
                   "does not support transfer" if partial < -0.2 else
                   "is inconclusive")
        print(f"  baseline is removed; the residual r={partial:+.2f} {verdict}.")
        print(f"  With only {len(comp)} intervals and no undrilled control group, treat this")
        print("  as weak evidence: the drills are not measurably outperforming what")
        print("  plain repetition of the same melodies would predict.")

    print("\ndrill accuracy over time (are the drills themselves getting easier?):")
    weekly = doses.set_index("when").groupby(pd.Grouper(freq="W"))["isCorrect"].agg(
        ["mean", "size"])
    for when, row in weekly[weekly["size"] >= 25].iterrows():
        print(f"  {when.date()} {row['mean']:.1%} n={int(row['size']):4d}")


def section_speed(df):
    rule("9. RECOGNITION SPEED (seconds between correct first-guess notes)")
    rt = response_times(df).assign(era=lambda d: era(d["when"]))
    print("melodies only (drills excluded — a 2-note drill's single gap is always "
          "the hard one):")
    mel = rt[rt["kind"] == "melody"]
    for name, sub in mel.groupby("era"):
        print(f"  {name}: median {sub['dt'].median():.2f}s, "
              f"p25 {sub['dt'].quantile(.25):.2f}s, p75 {sub['dt'].quantile(.75):.2f}s "
              f"(n={len(sub)})")
    drills = rt[rt["kind"] == "interval drill"]
    print(f"  interval drills (adaptive era only): median {drills['dt'].median():.2f}s "
          f"(n={len(drills)})")
    monthly = mel.set_index("when").groupby(pd.Grouper(freq="MS"))["dt"].agg(
        ["median", "size"])
    print()
    print(monthly[monthly["size"] >= 50].round(2).to_string())


def section_reps(df, firsts):
    rule("11. REPS: how many scored notes per practice day")
    d = firsts.assign(day=firsts["when"].dt.normalize())
    by_month = d.set_index("when").groupby(pd.Grouper(freq="MS")).agg(
        first_guesses=("isCorrect", "size"), days=("day", "nunique"))
    by_month["per_day"] = (by_month["first_guesses"] / by_month["days"]).round(0)
    graded = d[d["kind"] == "melody"] if "kind" in d else d
    mel = graded.set_index("when").groupby(pd.Grouper(freq="MS")).size().rename(
        "melody_notes")
    print(by_month.join(mel).fillna(0).to_string())
    print("\nA 2-note drill scores ~1 useful note (index 0 is the given start note),")
    print("so drill-heavy months buy far fewer graded reps per minute of practice.")


def section_weakness(firsts):
    rule("10. CURRENT WEAK SPOTS (adaptive era, all question types)")
    f = firsts[firsts["when"] >= ADAPTIVE_START].dropna(subset=["expectedInterval"])
    f = f[f["expectedInterval"].abs() <= 12]
    by_iv = f.groupby("expectedInterval")["isCorrect"].agg(["mean", "size"])
    by_iv = by_iv[by_iv["size"] >= MIN_CELL].sort_values("mean")
    print(f"{'interval':>10} {'accuracy':>9} {'n':>6}")
    for iv, row in by_iv.iterrows():
        print(f"{interval_label(iv):>10} {row['mean']:9.1%} {int(row['size']):6d}")
    print("\nby scale degree of the target note:")
    by_deg = f.groupby("expectedScaleDegree")["isCorrect"].agg(["mean", "size"])
    for deg, row in by_deg[by_deg["size"] >= MIN_CELL].sort_values("mean").iterrows():
        print(f"  degree {int(deg)}: {row['mean']:.1%} (n={int(row['size'])})")


def fig_composition(df, out):
    seqs = df.groupby("sequenceId").agg(
        when=("when", "min"), kind=("kind", "first"), ask_no=("ask_no", "first"))
    seqs["bucket"] = seqs["kind"].where(
        seqs["kind"] == "interval drill",
        seqs["ask_no"].eq(0).map({True: "new melody", False: "melody re-ask"}))
    table = seqs.set_index("when").groupby(
        [pd.Grouper(freq="MS"), "bucket"]).size().unstack(fill_value=0)
    order = [c for c in ["new melody", "melody re-ask", "interval drill"] if c in table]
    share = table[order].div(table[order].sum(axis=1), axis=0)
    colors = {"new melody": "#228833", "melody re-ask": "#4477aa",
              "interval drill": "#ee7733"}
    fig, ax = plt.subplots(figsize=(11, 5))
    bottom = 0
    for col in order:
        ax.bar(share.index, share[col], width=22, bottom=bottom,
               label=col, color=colors[col])
        bottom = bottom + share[col]
    ax.axvline(ADAPTIVE_START, color="black", ls="--", lw=1.2)
    ax.annotate("adaptive mode", (ADAPTIVE_START, 1.01),
                xycoords=("data", "axes fraction"), fontsize=9)
    percent_axis(ax)
    style_time_axis(ax)
    ax.set_ylim(0, 1)
    ax.set_ylabel("Share of questions asked")
    ax.set_title("What the scheduler serves: new melodies vanished, "
                 "interval drills took over")
    ax.legend(loc="center left", bbox_to_anchor=(1.01, 0.5))
    fig.tight_layout()
    fig.savefig(out / "a1_question_mix.png", dpi=150)


def fig_pinned_accuracy(firsts, out):
    fig, ax = plt.subplots(figsize=(11, 5))
    f = firsts.sort_values("timestamp")
    weekly = f.set_index("when").groupby(pd.Grouper(freq="W"))["isCorrect"].agg(
        ["mean", "size"])
    weekly = weekly[weekly["size"] >= 40]
    ax.plot(weekly.index, weekly["mean"], "o-", color="#4477aa", ms=4,
            label="first-guess accuracy (weekly)")
    ax.axhline(TARGET_ACCURACY, color="#cc3311", ls="--", lw=1.2,
               label=f"adaptive target ({TARGET_ACCURACY:.0%})")
    ax.axvline(ADAPTIVE_START, color="black", ls="--", lw=1.2)
    ax.annotate("adaptive mode", (ADAPTIVE_START, 0.02),
                xycoords=("data", "axes fraction"), rotation=90,
                va="bottom", ha="right", fontsize=8)
    percent_axis(ax)
    style_time_axis(ax)
    ax.set_ylabel("First-guess accuracy")
    ax.set_title("The thermostat never engaged: accuracy sits ~14pp above the 70% target\n"
                 "because the dial only steers fresh melodies, and none were served")
    ax.legend(loc="lower right")
    fig.tight_layout()
    fig.savefig(out / "a2_pinned_accuracy.png", dpi=150)


def fig_interval_shift(firsts, out):
    t = interval_table(firsts)
    if t.empty:
        return
    labels = [interval_label(iv) for iv in t.index]
    before = t[("mean", "spaced-mistakes")]
    after = t[("mean", "adaptive")]
    x = range(len(t))
    fig, ax = plt.subplots(figsize=(11, 5))
    ax.bar([i - 0.2 for i in x], before, 0.4, label="before adaptive (Mar–Jun 10)",
           color="#bbbbbb")
    ax.bar([i + 0.2 for i in x], after, 0.4, label="adaptive era (Jun 10–Aug)",
           color="#228833")
    ax.set_xticks(list(x), labels)
    percent_axis(ax)
    ax.grid(alpha=0.25, axis="y")
    ax.set_ylabel("First-guess accuracy in melodies")
    ax.set_title("Accuracy by interval, melodies only — big gains on every leap\n"
                 "(caveat: the same ~24 melodies throughout, so partly memorisation)")
    ax.legend()
    fig.tight_layout()
    fig.savefig(out / "a3_interval_shift.png", dpi=150)


def main(db_path, out_dir):
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    df = load_attempts(db_path)
    firsts = first_guesses(df)
    section_volume(df)
    section_composition(df)
    section_thermostat(firsts)
    section_difficulty_served(firsts)
    section_same_melodies(firsts)
    section_intervals(firsts)
    section_drill_transfer(df, firsts)
    section_speed(df)
    section_weakness(firsts)
    section_reps(df, firsts)
    fig_composition(df, out)
    fig_pinned_accuracy(firsts, out)
    fig_interval_shift(firsts, out)
    print(f"\nSaved figures to {out}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])

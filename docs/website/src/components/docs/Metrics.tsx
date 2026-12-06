import Link from "next/link";

/**
 * Measured results from benchmarks/state_management_comparison
 * (results/2026-12-06-macos-m4.json). Release mode, Apple M4. Keep this in
 * sync with that file; every page that shows numbers renders from here.
 */
export type Lib = "rxget" | "GetX" | "Bloc" | "Riverpod" | "MobX";

type Metric = {
  label: string;
  unit: string;
  digits: number;
  values: Record<Lib, number | null>;
  /** Differences are within run-to-run noise; never shown as a win. */
  noisy?: boolean;
};

export const metrics: Metric[] = [
  {
    label: "Notify 1M writes",
    unit: "ms",
    digits: 1,
    values: { rxget: 11.66, GetX: 10.39, Bloc: 49.55, Riverpod: 257.41, MobX: 573.17 },
  },
  {
    label: "Create 100k states",
    unit: "ms",
    digits: 1,
    values: { rxget: 16.03, GetX: 40.96, Bloc: 21.44, Riverpod: 180.38, MobX: 115.56 },
  },
  {
    label: "Dispose 100k states",
    unit: "ms",
    digits: 1,
    values: { rxget: 11.0, GetX: 47.42, Bloc: 96.14, Riverpod: 95.48, MobX: 6.18 },
  },
  {
    label: "Heap per state",
    unit: "B",
    digits: 0,
    values: { rxget: 258, GetX: 626, Bloc: 306, Riverpod: 1439, MobX: 1138 },
  },
  {
    label: "1M dependency lookups",
    unit: "ms",
    digits: 1,
    values: { rxget: 20.36, GetX: 620.08, Bloc: null, Riverpod: 114.28, MobX: null },
  },
  {
    label: "Frame, 1 of 1000 widgets updated (median)",
    unit: "ms",
    digits: 2,
    noisy: true,
    values: { rxget: 1.45, GetX: 1.53, Bloc: 1.77, Riverpod: 1.5, MobX: 1.72 },
  },
  {
    label: "Stale rebuilds (of 99)",
    unit: "",
    digits: 0,
    values: { rxget: 0, GetX: 99, Bloc: 0, Riverpod: 0, MobX: 0 },
  },
  {
    label: "Packages beyond Flutter SDK",
    unit: "",
    digits: 0,
    values: { rxget: 0, GetX: 1, Bloc: 3, Riverpod: 25, MobX: 2 },
  },
];

function ratio(r: number, o: number): string {
  if (r === o) return "same";
  if (r === 0 || o === 0) return r < o ? "better" : "worse";
  const x = o / r;
  const f = x >= 1 ? x : 1 / x;
  const t = f < 1.1 ? "≈ tie" : `${f.toFixed(f >= 10 ? 0 : 1)}× ${x >= 1 ? "better" : "worse"}`;
  return t;
}

/** rxget against one other library, every measured metric, lower is better. */
export function MetricsVs({ other }: { other: Exclude<Lib, "rxget"> }) {
  return (
    <div className="not-prose my-6 overflow-x-auto">
      <table className="w-full border-collapse text-sm">
        <thead>
          <tr className="border-b border-border text-left">
            <th className="py-2 pr-4 font-semibold">Metric (lower is better)</th>
            <th className="py-2 pr-4 font-semibold text-primary">rxget</th>
            <th className="py-2 pr-4 font-semibold">{other}</th>
            <th className="py-2 font-semibold">rxget is</th>
          </tr>
        </thead>
        <tbody className="text-muted-foreground">
          {metrics.map((m) => {
            const r = m.values.rxget;
            const o = m.values[other];
            const fmt = (v: number | null) =>
              v === null ? "n/a" : `${v.toFixed(m.digits)}${m.unit ? " " + m.unit : ""}`;
            const verdict =
              r === null || o === null ? "—" : m.noisy ? "within noise" : ratio(r, o);
            return (
              <tr key={m.label} className="border-b border-border/50">
                <td className="py-2 pr-4 text-foreground">{m.label}</td>
                <td className="py-2 pr-4 font-mono text-xs">{fmt(r)}</td>
                <td className="py-2 pr-4 font-mono text-xs">{fmt(o)}</td>
                <td
                  className={
                    "py-2 " +
                    (verdict.includes("better")
                      ? "text-primary"
                      : verdict.includes("worse")
                        ? "text-amber-600 dark:text-amber-400"
                        : "")
                  }
                >
                  {verdict}
                </td>
              </tr>
            );
          })}
        </tbody>
      </table>
      <p className="mt-2 text-xs text-muted-foreground">
        Release build, Apple M4, median of 3×7 runs. Method, caveats and every
        library side by side: <Link href="/docs/benchmarks">Benchmarks</Link>.
      </p>
    </div>
  );
}

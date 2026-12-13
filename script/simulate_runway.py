"""Offline counterexamples for quota extrapolation. No real observations or I/O."""
from statistics import mean, median

# Observed percentage points, minutes apart. Last element is held out at +15.
# Truth here is simulated; no data is interpolated.
SCENARIOS = {
    "steady": ([10, 15, 20, 25, 30], 35),
    "idle": ([10, 15, 20, 20, 20], 20),
    "burst_then_idle": ([10, 10, 10, 10, 50], 50),
    "burst_continues": ([10, 10, 10, 10, 50], 90),
    "other_device": ([10, 15, 20, 25, 30], 95),
    "correction": ([10, 20, 30, 25, 30], 31),
    "manual_reset": ([60, 75, 90, 0, 5], 10),
    "idle_then_burst": ([10, 10, 10, 10, 10], 50),
    "sparse": ([10, 30], 30),
    "sleep": ([10, 15, 20, 25, 30], 30),
    "new_cycle": ([10, 15, 20, 25, 30], 0),
    "unknown_account": ([10, 15, 20, 25, 30], 10),
}


def estimates(name, values):
    times = list(range(0, 15 * len(values), 15))
    if name == "sleep":
        times[-1] += 240
    if name == "sparse":
        times[-1] += 75

    def delta(i, j):
        return 15 * (values[j] - values[i]) / (times[j] - times[i])

    slopes = [delta(i - 1, i) for i in range(1, len(values))]
    pairwise = [delta(i, j) for j in range(1, len(values)) for i in range(j)]
    recent = delta(0, -1)
    robust = median(pairwise)
    weighted = sum((i + 1) * v for i, v in enumerate(slopes)) / sum(range(1, len(values)))
    changed = abs(slopes[-1] - median(slopes)) > 5
    continuous = name not in {"sleep", "new_cycle", "unknown_account", "manual_reset"}
    confident = (continuous and len(slopes) >= 4 and min(slopes) > 0
                 and max(slopes) - min(slopes) <= 2 and not changed)
    return {"last_pair": slopes[-1], "window_mean": recent, "median_slope": robust,
            "weighted": weighted, "change_point": slopes[-1] if changed else recent,
            "gated": robust if confident else None}


def evaluate():
    errors = {}
    for name, (history, truth) in SCENARIOS.items():
        for model, predicted_change in estimates(name, history).items():
            if predicted_change is None:
                continue
            estimate = min(100, max(0, history[-1] + predicted_change))
            errors.setdefault(model, []).append(abs(estimate - truth))
    return errors


if __name__ == "__main__":
    print("model covered total MAE_pp worst_pp")
    for model, errors in evaluate().items():
        print(model, len(errors), len(SCENARIOS), f"{mean(errors):.2f}", f"{max(errors):.2f}")

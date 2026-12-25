# src/ml — Anomaly-detection prototype (Phase 3)

IsolationForest model over per-minute, per-source aggregates of the
campus event stream. See `anomaly_model.py` for the full design and
`../../reports/03-ml-evaluation.md` for the evaluated numbers.

## Run

```bash
cd ~/workspace/ssd-lab-final
.venv-p3/bin/python src/ml/anomaly_model.py            # seed 42 (reported run)
.venv-p3/bin/python src/ml/anomaly_model.py --seed 7   # stability check
.venv-p3/bin/python src/ml/anomaly_model.py --save-model model.joblib
```

## Results (real run, synthetic data, seed 42)

Precision 1.0000, recall 0.9667, F1 0.9831 on a 600-sample held-out
test set (30 anomalies). Full numbers in `reports/03-ml-evaluation.md`.

## Status

Prototype, evaluated on synthetic data (fixed seed 42). No live
brokers run in this environment, so real-traffic evaluation must
happen on the laptop: replace `generate_dataset()` with a reader over
real consumer aggregates (same four features, same order) and re-run.

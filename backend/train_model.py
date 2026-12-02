"""Train + evaluate ONE multiclass model on the real UNSW-NB15 train/test CSVs.

    python train_model.py                      # compat profile (works for replay and live)
    python train_model.py --profile full       # all UNSW-NB15 features (replay only)

Pipeline = imputer/encoder (fit on TRAIN only) + RandomForest. Evaluation uses the TEST file only.
Outputs: models/nids_model.joblib and models/metrics.json. Nothing here is synthetic.
"""
import argparse
import json
import sys
import time
from datetime import datetime, timezone
from pathlib import Path

import joblib
import numpy as np
import pandas as pd
import sklearn
from sklearn.compose import ColumnTransformer
from sklearn.ensemble import RandomForestClassifier
from sklearn.impute import SimpleImputer
from sklearn.metrics import (accuracy_score, classification_report, confusion_matrix,
                             precision_recall_fscore_support)
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OrdinalEncoder

sys.path.insert(0, str(Path(__file__).resolve().parent))
from app import config  # noqa: E402
from app.features import (NORMAL, PROFILES, TARGET_CANDIDATES, clean_label, normalize_columns,  # noqa: E402
                          prepare_features)


def load(path: Path) -> pd.DataFrame:
    if not path.exists():
        sys.exit(f"File not found: {path}\nPut your UNSW-NB15 CSVs there or set TRAIN_CSV / TEST_CSV in .env")
    return normalize_columns(pd.read_csv(path, low_memory=False))


def inspect(name: str, df: pd.DataFrame):
    print(f"\n=== {name}: {df.shape[0]} rows x {df.shape[1]} columns ===")
    print("columns:", list(df.columns))
    miss = df.isna().sum()
    miss = miss[miss > 0]
    print("columns with missing values:", dict(miss) if len(miss) else "none")


def find_target(df: pd.DataFrame) -> str:
    for c in TARGET_CANDIDATES:
        if c in df.columns:
            return c
    sys.exit(f"Target column not found. Expected one of {TARGET_CANDIDATES}. Columns: {list(df.columns)}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--train", type=Path, default=config.TRAIN_CSV)
    ap.add_argument("--test", type=Path, default=config.TEST_CSV)
    ap.add_argument("--profile", choices=list(PROFILES), default="compat")
    ap.add_argument("--trees", type=int, default=300)
    args = ap.parse_args()

    train, test = load(args.train), load(args.test)
    inspect("TRAIN", train)
    inspect("TEST", test)
    target = find_target(train)
    if target not in test.columns:
        sys.exit(f"Target '{target}' missing from the test file")

    y_train = train[target].map(clean_label)
    y_test = test[target].map(clean_label)
    print("\nTrain class distribution:\n", y_train.value_counts().to_string())
    print("\nTest class distribution:\n", y_test.value_counts().to_string())

    numeric_all, categorical_all = PROFILES[args.profile]
    numeric = [c for c in numeric_all if c in train.columns and c in test.columns]
    categorical = [c for c in categorical_all if c in train.columns and c in test.columns]
    dropped = [c for c in numeric_all + categorical_all if c not in numeric + categorical]
    if dropped:
        print(f"\nWARNING: profile features absent from the files and excluded: {dropped}")
    features = numeric + categorical
    if not features:
        sys.exit("No usable feature columns found")

    X_train = prepare_features(train, features, categorical)
    X_test = prepare_features(test, features, categorical)

    # Leakage check (informational): test rows whose features are identical to a train row.
    h_tr = set(pd.util.hash_pandas_object(X_train.astype(str), index=False))
    overlap = int(pd.util.hash_pandas_object(X_test.astype(str), index=False).isin(h_tr).sum())
    print(f"\nTest rows with feature vector identical to a train row: {overlap} / {len(X_test)}")

    pre = ColumnTransformer([
        ("num", SimpleImputer(strategy="median"), numeric),
        ("cat", Pipeline([
            ("imp", SimpleImputer(strategy="most_frequent")),
            ("enc", OrdinalEncoder(handle_unknown="use_encoded_value", unknown_value=-1)),
        ]), categorical),
    ])
    clf = RandomForestClassifier(n_estimators=args.trees, class_weight="balanced_subsample",
                                 n_jobs=-1, random_state=42)
    pipe = Pipeline([("pre", pre), ("clf", clf)])

    print(f"\nTraining ({args.profile} profile, {len(features)} features)...")
    t0 = time.time()
    pipe.fit(X_train, y_train)
    print(f"Trained in {time.time() - t0:.1f}s")

    y_pred = pipe.predict(X_test)
    labels = sorted(set(y_train) | set(y_test))
    p_m, r_m, f_m, _ = precision_recall_fscore_support(y_test, y_pred, average="macro", zero_division=0)
    p_w, r_w, f_w, _ = precision_recall_fscore_support(y_test, y_pred, average="weighted", zero_division=0)
    yt_bin = (y_test != NORMAL).to_numpy()
    yp_bin = (np.asarray(y_pred) != NORMAL)
    p_b, r_b, f_b, _ = precision_recall_fscore_support(yt_bin, yp_bin, average="binary", zero_division=0)

    # Latency: single-threaded inference, as the API runs it.
    pipe.named_steps["clf"].n_jobs = 1
    idx = np.random.RandomState(0).choice(len(X_test), min(300, len(X_test)), replace=False)
    rows = [X_test.iloc[[i]] for i in idx]
    for r in rows[:20]:
        pipe.predict_proba(r)
    single = []
    for r in rows:
        t = time.perf_counter()
        pipe.predict_proba(r)
        single.append((time.perf_counter() - t) * 1000)
    batch = X_test.iloc[:1000]
    t = time.perf_counter()
    pipe.predict_proba(batch)
    batch_ms = (time.perf_counter() - t) * 1000

    metrics = {
        "evaluated_on": args.test.name,
        "profile": args.profile,
        "trained_at": datetime.now(timezone.utc).isoformat(),
        "dataset": {
            "train_rows": len(train), "test_rows": len(test), "features": features,
            "excluded_profile_features": dropped,
            "class_distribution_train": y_train.value_counts().to_dict(),
            "class_distribution_test": y_test.value_counts().to_dict(),
            "test_rows_identical_to_train": overlap,
        },
        "accuracy": accuracy_score(y_test, y_pred),
        "macro": {"precision": p_m, "recall": r_m, "f1": f_m},
        "weighted": {"precision": p_w, "recall": r_w, "f1": f_w},
        "binary_attack_vs_normal": {"precision": p_b, "recall": r_b, "f1": f_b},
        "labels": labels,
        "per_class": classification_report(y_test, y_pred, labels=labels, output_dict=True, zero_division=0),
        "confusion_matrix": confusion_matrix(y_test, y_pred, labels=labels).tolist(),
        "latency": {
            "single_flow_ms_mean": float(np.mean(single)),
            "single_flow_ms_p95": float(np.percentile(single, 95)),
            "batch_1000_ms": batch_ms,
            "throughput_flows_per_s": float(len(batch) / (batch_ms / 1000)),
        },
    }
    bundle = {"pipeline": pipe, "features": features, "numeric": numeric, "categorical": categorical,
              "classes": list(pipe.classes_), "profile": args.profile, "normal_label": NORMAL,
              "trained_at": metrics["trained_at"], "sklearn_version": sklearn.__version__}

    config.MODEL_PATH.parent.mkdir(parents=True, exist_ok=True)
    joblib.dump(bundle, config.MODEL_PATH, compress=3)
    config.METRICS_PATH.write_text(json.dumps(metrics, indent=2, default=float))

    print("\n" + classification_report(y_test, y_pred, labels=labels, zero_division=0))
    print(f"Accuracy {metrics['accuracy']:.4f} | macro-F1 {f_m:.4f} | weighted-F1 {f_w:.4f}")
    print(f"Latency: {metrics['latency']['single_flow_ms_mean']:.2f} ms/flow (mean), "
          f"{metrics['latency']['throughput_flows_per_s']:.0f} flows/s batched")
    print(f"\nSaved {config.MODEL_PATH}\nSaved {config.METRICS_PATH}")


if __name__ == "__main__":
    main()

"""Loads the serialized pipeline and runs inference."""
import joblib
import numpy as np

SEVERITY_BASE = {  # heuristic policy (documented in README), editable here
    "Worms": "critical", "Backdoor": "critical", "Shellcode": "critical",
    "Exploits": "high", "DoS": "high",
    "Fuzzers": "medium", "Reconnaissance": "medium", "Analysis": "medium", "Generic": "medium",
}
SEVERITY_RANK = {"low": 1, "medium": 2, "high": 3, "critical": 4}
_BY_RANK = {v: k for k, v in SEVERITY_RANK.items()}


def severity_for(category: str, confidence: float) -> str:
    rank = SEVERITY_RANK[SEVERITY_BASE.get(category, "medium")]
    if confidence < 0.5:  # low-confidence detections are downgraded one level
        rank = max(1, rank - 1)
    return _BY_RANK[rank]


class ModelService:
    def __init__(self, path):
        bundle = joblib.load(path)
        self.pipeline = bundle["pipeline"]
        self.features: list[str] = bundle["features"]
        self.numeric: list[str] = bundle["numeric"]
        self.categorical: list[str] = bundle["categorical"]
        self.classes = [str(c) for c in bundle["classes"]]
        self.profile: str = bundle["profile"]
        self.normal_label: str = bundle["normal_label"]
        self.trained_at: str = bundle["trained_at"]

    def predict(self, X):
        """X: prepared DataFrame. Returns (categories, confidences, probability matrix)."""
        proba = self.pipeline.predict_proba(X)
        idx = proba.argmax(axis=1)
        classes = np.array(self.classes)
        return classes[idx], proba.max(axis=1), proba

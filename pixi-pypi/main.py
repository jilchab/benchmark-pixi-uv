import time

import numpy as np
import pandas as pd


def heavy_numpy(size: int = 2000) -> float:
    """Matrix multiplication + linear algebra — CPU heavy."""
    rng = np.random.default_rng(seed=42)
    a = rng.standard_normal((size, size))
    b = rng.standard_normal((size, size))
    product = a @ b
    # Eigenvalues on a large matrix is genuinely heavy work.
    eigenvalues = np.linalg.eigvals(product[:500, :500])
    return float(np.abs(eigenvalues).sum())


def heavy_pandas(rows: int = 5_000_000) -> float:
    """Build a large DataFrame and run group-by aggregations."""
    rng = np.random.default_rng(seed=0)
    df = pd.DataFrame(
        {
            "group": rng.integers(0, 1000, size=rows),
            "value_a": rng.standard_normal(rows),
            "value_b": rng.standard_normal(rows),
        }
    )
    df["product"] = df["value_a"] * df["value_b"]
    summary = df.groupby("group").agg(
        mean_a=("value_a", "mean"),
        std_b=("value_b", "std"),
        total=("product", "sum"),
    )
    return float(summary["total"].sum())


def main() -> None:
    start = time.perf_counter()

    numpy_result = heavy_numpy()
    pandas_result = heavy_pandas()

    elapsed = time.perf_counter() - start
    print(f"NumPy result:  {numpy_result:.4f}")
    print(f"Pandas result: {pandas_result:.4f}")
    print(f"Total time:    {elapsed:.2f}s")


if __name__ == "__main__":
    main()
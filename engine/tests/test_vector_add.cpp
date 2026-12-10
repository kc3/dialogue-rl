#include <gtest/gtest.h>

#include <vector>

#include "dlrl/vector_add.h"

namespace {

bool has_gpu() {
  int count = 0;
  return cudaGetDeviceCount(&count) == cudaSuccess && count > 0;
}

TEST(VectorAdd, MatchesHost) {
  if (!has_gpu()) GTEST_SKIP() << "no CUDA device";
  const int n = 1 << 20;
  std::vector<float> a(n), b(n), c(n);
  for (int i = 0; i < n; ++i) { a[i] = 0.5f * i; b[i] = 2.0f; }

  float *da, *db, *dc;
  const size_t bytes = n * sizeof(float);
  ASSERT_EQ(cudaMalloc(&da, bytes), cudaSuccess);
  ASSERT_EQ(cudaMalloc(&db, bytes), cudaSuccess);
  ASSERT_EQ(cudaMalloc(&dc, bytes), cudaSuccess);
  cudaMemcpy(da, a.data(), bytes, cudaMemcpyHostToDevice);
  cudaMemcpy(db, b.data(), bytes, cudaMemcpyHostToDevice);

  ASSERT_EQ(dlrl::vector_add(da, db, dc, n), cudaSuccess);
  ASSERT_EQ(cudaMemcpy(c.data(), dc, bytes, cudaMemcpyDeviceToHost), cudaSuccess);
  for (int i = 0; i < n; ++i) ASSERT_FLOAT_EQ(c[i], a[i] + b[i]) << "at " << i;

  cudaFree(da); cudaFree(db); cudaFree(dc);
}

}  // namespace

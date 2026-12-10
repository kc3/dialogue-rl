#include "dlrl/vector_add.h"

namespace dlrl {
namespace {

__global__ void vector_add_kernel(const float* a, const float* b, float* c, int n) {
  const int i = blockIdx.x * blockDim.x + threadIdx.x;
  if (i < n) c[i] = a[i] + b[i];
}

}  // namespace

cudaError_t vector_add(const float* a, const float* b, float* c, int n, cudaStream_t stream) {
  constexpr int kThreads = 256;
  const int blocks = (n + kThreads - 1) / kThreads;
  vector_add_kernel<<<blocks, kThreads, 0, stream>>>(a, b, c, n);
  return cudaGetLastError();
}

}  // namespace dlrl

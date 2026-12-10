#pragma once

#include <cuda_runtime.h>

namespace dlrl {

// c = a + b on the device. All pointers are device memory of length n.
cudaError_t vector_add(const float* a, const float* b, float* c, int n, cudaStream_t stream = nullptr);

}  // namespace dlrl

#include "AudioRing.h"
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

// Exactly one writer (the Core Audio callback) and one reader (the pump).
// Never wait, allocate or call Swift on the real-time thread.
enum { capacity = 1 << 19 };
struct SampleRing {
  _Atomic size_t read, written;
  _Atomic bool failed;
  float samples[capacity];
};

SampleRing *ringCreate(void) { return calloc(1, sizeof(SampleRing)); }
void ringDestroy(SampleRing *r) { free(r); }
bool ringFailed(SampleRing *r) { return atomic_load(&r->failed); }

void ringPush(SampleRing *r, const float *src, size_t n) {
  size_t w = atomic_load(&r->written);
  if (n > capacity - (w - atomic_load(&r->read))) {
    atomic_store(&r->failed, true);
    return;
  }
  size_t pos = w % capacity;
  size_t first = n < capacity - pos ? n : capacity - pos;
  memcpy(r->samples + pos, src, first * sizeof(float));
  memcpy(r->samples, src + first, (n - first) * sizeof(float));
  atomic_store(&r->written, w + n);
}

size_t ringPop(SampleRing *r, float *dest, size_t limit) {
  size_t start = atomic_load(&r->read);
  size_t n = atomic_load(&r->written) - start;
  if (n > limit)
    n = limit;
  size_t pos = start % capacity;
  size_t first = n < capacity - pos ? n : capacity - pos;
  memcpy(dest, r->samples + pos, first * sizeof(float));
  memcpy(dest + first, r->samples, (n - first) * sizeof(float));
  atomic_store(&r->read, start + n);
  return n;
}

static OSStatus capture(AudioDeviceID device, const AudioTimeStamp *now,
                        const AudioBufferList *input,
                        const AudioTimeStamp *inputTime,
                        AudioBufferList *output,
                        const AudioTimeStamp *outputTime, void *context) {
  SampleRing *r = context;
  if (!input || !input->mNumberBuffers)
    return noErr;
  const AudioBuffer *b = input->mBuffers;
  if (!b->mData || !b->mDataByteSize)
    return noErr;
  if (b->mNumberChannels != 1 || b->mDataByteSize % sizeof(float)) {
    atomic_store(&r->failed, true);
    return noErr;
  }
  ringPush(r, b->mData, b->mDataByteSize / sizeof(float));
  return noErr;
}

OSStatus ringAttach(SampleRing *r, AudioDeviceID device,
                    AudioDeviceIOProcID *id) {
  return AudioDeviceCreateIOProcID(device, capture, r, id);
}

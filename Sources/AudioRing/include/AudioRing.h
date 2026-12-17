#pragma once
#include <CoreAudio/CoreAudio.h>
#include <stdbool.h>

typedef struct SampleRing SampleRing;
SampleRing *ringCreate(void);
void ringDestroy(SampleRing *);
void ringPush(SampleRing *, const float *, size_t);
size_t ringPop(SampleRing *, float *, size_t);
bool ringFailed(SampleRing *);
OSStatus ringAttach(SampleRing *, AudioDeviceID, AudioDeviceIOProcID *);

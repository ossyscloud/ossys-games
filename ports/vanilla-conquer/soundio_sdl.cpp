// The game's sound through SDL's audio, for Vanilla Conquer as modified for OSSys: it implements the interface the
// release's OpenAL driver implements (common/soundio_imp.h), and soundio_common.cpp (the release's mixer of sound
// effects and music) calls it. Each sample tracker is a queue of a few buffers of the game's samples (8 or 16 bits,
// mono or stereo, at their own rate), played in SDL's audio callback, resampled (linear) to the device's rate and
// mixed with the others at their volumes, as an OpenAL source plays the buffers queued on it.
//
// Part of the modified program, under the GNU General Public License, version 3, with the additional terms under its
// section 7 that License.txt gives (they are those of the whole program). Written for OSSys; not part of the
// original release.
#include "soundio_imp.h"
#include <SDL.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

namespace
{
    // As many buffers as the game may have queued on one tracker (the OpenAL driver has two; one more covers a
    // frame of the game's that comes late).
    const int BUFFER_COUNT = 3;
    const int MAX_TRACKERS = 32;

    struct Buffer
    {
        uint8_t* Data;
        size_t Size;     // in bytes
        size_t Capacity; // allocated
    };

    SDL_AudioDeviceID Device = 0;
    int DeviceRate = 22050;
    bool ReverseChannels = false;
    SampleTrackerTypeImp* Trackers[MAX_TRACKERS];
} // namespace

struct SampleTrackerTypeImp
{
    int Bits;     // 8 (unsigned) or 16 (signed)
    int Channels; // 1 or 2
    int Rate;
    Buffer Buffers[BUFFER_COUNT];
    int Head;      // the buffer playing
    int Queued;    // buffers queued, from Head
    uint32_t Pos;  // the frame playing in the Head buffer
    uint32_t Frac; // and how far past it, in 1/65536ths of a frame
    int Volume;    // 0 to 65536
    bool Playing;
};

namespace
{
    inline int Frame_Bytes(const SampleTrackerTypeImp* st)
    {
        return (st->Bits / 8) * st->Channels;
    }

    // One channel of the frame at <frame> of the buffer <b>, as a 16-bit value.
    inline int Sample_At(const SampleTrackerTypeImp* st, const Buffer& b, uint32_t frame, int channel)
    {
        size_t i = (size_t)frame * st->Channels + (st->Channels == 2 ? channel : 0);
        if (st->Bits == 16) {
            return ((const int16_t*)b.Data)[i];
        }
        return ((int)b.Data[i] - 128) << 8;
    }

    // Adds what the tracker plays next to <mix> (frames of left and right), moving it on; ends its play when its
    // queue runs out.
    void Mix_Tracker(SampleTrackerTypeImp* st, int32_t* mix, int frames)
    {
        const uint32_t step = (uint32_t)(((uint64_t)st->Rate << 16) / DeviceRate);
        const int fb = Frame_Bytes(st);
        for (int f = 0; f < frames; ++f) {
            const Buffer* b = &st->Buffers[st->Head];
            uint32_t count = (uint32_t)(b->Size / fb);
            while (st->Pos >= count) {
                // That buffer is played: it becomes free.
                st->Pos -= count;
                st->Head = (st->Head + 1) % BUFFER_COUNT;
                if (--st->Queued == 0) {
                    st->Pos = 0;
                    st->Frac = 0;
                    st->Playing = false;
                    return;
                }
                b = &st->Buffers[st->Head];
                count = (uint32_t)(b->Size / fb);
            }
            // The next frame, for the interpolation: in this buffer, or the first of the next one queued.
            const Buffer* nb = b;
            uint32_t next = st->Pos + 1;
            if (next >= count) {
                if (st->Queued > 1) {
                    nb = &st->Buffers[(st->Head + 1) % BUFFER_COUNT];
                    next = 0;
                } else {
                    next = st->Pos;
                }
            }
            for (int c = 0; c < 2; ++c) {
                int a = Sample_At(st, *b, st->Pos, c);
                int z = Sample_At(st, *nb, next, c);
                int s = a + (int)(((int64_t)(z - a) * st->Frac) >> 16);
                mix[f * 2 + c] += (int32_t)(((int64_t)s * st->Volume) >> 16);
            }
            st->Frac += step;
            st->Pos += st->Frac >> 16;
            st->Frac &= 0xffff;
        }
    }

    void SDLCALL Audio_Callback(void*, Uint8* stream, int len)
    {
        const int frames = len / 4;
        static int32_t* mix = nullptr;
        static int mix_frames = 0;
        if (frames > mix_frames) {
            free(mix);
            mix = (int32_t*)malloc(sizeof(int32_t) * 2 * frames);
            mix_frames = mix ? frames : 0;
            if (!mix) {
                memset(stream, 0, len);
                return;
            }
        }
        memset(mix, 0, sizeof(int32_t) * 2 * frames);
        for (int i = 0; i < MAX_TRACKERS; ++i) {
            SampleTrackerTypeImp* st = Trackers[i];
            // (A silent one plays through its queue too: the game waits for it to end.)
            if (st && st->Playing && st->Queued > 0) {
                Mix_Tracker(st, mix, frames);
            }
        }
        int16_t* out = (int16_t*)stream;
        for (int f = 0; f < frames; ++f) {
            int32_t l = mix[f * 2], r = mix[f * 2 + 1];
            if (ReverseChannels) {
                int32_t t = l;
                l = r;
                r = t;
            }
            out[f * 2] = (int16_t)(l > 32767 ? 32767 : l < -32768 ? -32768 : l);
            out[f * 2 + 1] = (int16_t)(r > 32767 ? 32767 : r < -32768 ? -32768 : r);
        }
    }

    struct Lock
    {
        Lock()
        {
            if (Device) {
                SDL_LockAudioDevice(Device);
            }
        }
        ~Lock()
        {
            if (Device) {
                SDL_UnlockAudioDevice(Device);
            }
        }
    };
} // namespace

bool SoundImp_Init(int bits_per_sample, bool stereo, int rate, bool reverse_channels)
{
    if (Device) {
        return true;
    }
    if (SDL_InitSubSystem(SDL_INIT_AUDIO) != 0) {
        return false;
    }
    SDL_AudioSpec want, have;
    SDL_zero(want);
    want.freq = rate > 0 ? rate : 22050;
    want.format = AUDIO_S16SYS;
    want.channels = 2;
    want.samples = 1024;
    want.callback = Audio_Callback;
    Device = SDL_OpenAudioDevice(nullptr, 0, &want, &have, SDL_AUDIO_ALLOW_FREQUENCY_CHANGE);
    if (!Device) {
        SDL_QuitSubSystem(SDL_INIT_AUDIO);
        return false;
    }
    DeviceRate = have.freq;
    ReverseChannels = reverse_channels;
    SDL_PauseAudioDevice(Device, 0);
    return true;
}

void SoundImp_Shutdown()
{
    if (Device) {
        SDL_CloseAudioDevice(Device);
        Device = 0;
        SDL_QuitSubSystem(SDL_INIT_AUDIO);
    }
}

void SoundImp_PauseSound()
{
    if (Device) {
        SDL_PauseAudioDevice(Device, 1);
    }
}

bool SoundImp_ResumeSound()
{
    if (!Device) {
        return false;
    }
    SDL_PauseAudioDevice(Device, 0);
    return true;
}

SampleTrackerTypeImp* SoundImp_Init_Sample(int bits_per_sample, bool stereo, int rate)
{
    SampleTrackerTypeImp* st = (SampleTrackerTypeImp*)calloc(1, sizeof(SampleTrackerTypeImp));
    if (!st) {
        return nullptr;
    }
    st->Bits = bits_per_sample == 16 ? 16 : 8;
    st->Channels = stereo ? 2 : 1;
    st->Rate = rate > 0 ? rate : 22050;
    st->Volume = 65536;
    Lock lock;
    for (int i = 0; i < MAX_TRACKERS; ++i) {
        if (!Trackers[i]) {
            Trackers[i] = st;
            return st;
        }
    }
    free(st);
    return nullptr;
}

void SoundImp_Shutdown_Sample(SampleTrackerTypeImp* st)
{
    {
        Lock lock;
        for (int i = 0; i < MAX_TRACKERS; ++i) {
            if (Trackers[i] == st) {
                Trackers[i] = nullptr;
            }
        }
    }
    for (int i = 0; i < BUFFER_COUNT; ++i) {
        free(st->Buffers[i].Data);
    }
    free(st);
}

void SoundImp_Set_Sample_Attributes(SampleTrackerTypeImp* st, int bits_per_sample, bool stereo, int rate)
{
    Lock lock;
    st->Bits = bits_per_sample == 16 ? 16 : 8;
    st->Channels = stereo ? 2 : 1;
    st->Rate = rate > 0 ? rate : 22050;
}

void SoundImp_Set_Sample_Volume(SampleTrackerTypeImp* st, unsigned int volume)
{
    Lock lock;
    st->Volume = volume > 65536 ? 65536 : (int)volume;
}

void SoundImp_Buffer_Sample_Data(SampleTrackerTypeImp* st, const void* data, size_t datalen)
{
    Lock lock;
    if (st->Queued >= BUFFER_COUNT) {
        // (The game asks how many are free first; were none, the oldest would be dropped, as OpenAL's driver
        // unqueues one.)
        st->Head = (st->Head + 1) % BUFFER_COUNT;
        st->Queued--;
        st->Pos = 0;
        st->Frac = 0;
    }
    Buffer& b = st->Buffers[(st->Head + st->Queued) % BUFFER_COUNT];
    if (b.Capacity < datalen) {
        uint8_t* p = (uint8_t*)realloc(b.Data, datalen);
        if (!p) {
            return;
        }
        b.Data = p;
        b.Capacity = datalen;
    }
    memcpy(b.Data, data, datalen);
    // (Whole frames only.)
    b.Size = datalen - datalen % Frame_Bytes(st);
    if (b.Size > 0) {
        st->Queued++;
    }
}

int SoundImp_Get_Sample_Free_Buffer_Count(SampleTrackerTypeImp* st)
{
    Lock lock;
    return BUFFER_COUNT - st->Queued;
}

void SoundImp_Start_Sample(SampleTrackerTypeImp* st)
{
    Lock lock;
    if (st->Queued > 0) {
        st->Playing = true;
    }
}

void SoundImp_Stop_Sample(SampleTrackerTypeImp* st)
{
    Lock lock;
    st->Playing = false;
    st->Queued = 0;
    st->Head = 0;
    st->Pos = 0;
    st->Frac = 0;
}

bool SoundImp_Sample_Status(SampleTrackerTypeImp* st)
{
    Lock lock;
    return st->Playing;
}

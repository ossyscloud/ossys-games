// madcheck: decodes an MPEG audio file with libmad, to its end, and says what came of it. For the test of the
// library as OSSys builds it (components/ossys-games/tests/media.test.ts gives it streams that are not well formed: a
// frame cut short, lengths the data does not have); not in the image. OSSys's own; GPL-2.0-or-later, as the library
// it is linked with.
//
//   madcheck <file>...
//
// For each file a line: "<file>: frames=<n> errors=<n> peak=<n> end=<why>", once for the file as it is and once with
// MAD_BUFFER_GUARD zero bytes after it (":guarded"), as a player gives a stream's end so that its last frame is
// decoded. frames: those decoded and synthesised; errors: the recoverable errors on the way (a bad frame, skipped);
// peak: the loudest sample's size (of 2^28); end: the error that ended it ("buflen": the data ran out, the usual end).
#include <mad.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static const char *why(enum mad_error e) {
  switch (e) {
    case MAD_ERROR_NONE: return "none";
    case MAD_ERROR_BUFLEN: return "buflen";
    case MAD_ERROR_BUFPTR: return "bufptr";
    case MAD_ERROR_NOMEM: return "nomem";
    default: return "other";
  }
}

static void decode(const char *name, const char *how, const unsigned char *data, unsigned long len) {
  struct mad_stream stream;
  struct mad_frame frame;
  struct mad_synth synth;
  unsigned long frames = 0, errors = 0;
  long peak = 0;
  mad_stream_init(&stream);
  mad_frame_init(&frame);
  mad_synth_init(&synth);
  mad_stream_buffer(&stream, data, len);
  for (;;) {
    if (mad_frame_decode(&frame, &stream) == -1) {
      // (A stream that made no progress for ever would be a fault of its own: a million errors are enough.)
      if (!MAD_RECOVERABLE(stream.error) || ++errors > 1000000) break;
      continue;
    }
    mad_synth_frame(&synth, &frame);
    frames++;
    for (unsigned ch = 0; ch < synth.pcm.channels; ch++) {
      for (unsigned i = 0; i < synth.pcm.length; i++) {
        long v = synth.pcm.samples[ch][i];
        if (v < 0) v = -v;
        if (v > peak) peak = v;
      }
    }
  }
  printf("%s%s: frames=%lu errors=%lu peak=%ld end=%s\n", name, how, frames, errors, peak, why(stream.error));
  mad_synth_finish(&synth);
  mad_frame_finish(&frame);
  mad_stream_finish(&stream);
}

int main(int argc, char **argv) {
  for (int a = 1; a < argc; a++) {
    FILE *f = fopen(argv[a], "rb");
    if (!f) { printf("%s: cannot be read\n", argv[a]); return 1; }
    fseek(f, 0, SEEK_END);
    long len = ftell(f);
    rewind(f);
    // (Each in a block of exactly its size, so that a read past the end is past the block.)
    unsigned char *plain = malloc(len > 0 ? (size_t)len : 1), *guarded = calloc((size_t)len + MAD_BUFFER_GUARD, 1);
    if (!plain || !guarded || fread(plain, 1, (size_t)len, f) != (size_t)len) { printf("%s: cannot be read\n", argv[a]); return 1; }
    fclose(f);
    memcpy(guarded, plain, (size_t)len);
    decode(argv[a], "", plain, (unsigned long)len);
    decode(argv[a], ":guarded", guarded, (unsigned long)len + MAD_BUFFER_GUARD);
    free(plain);
    free(guarded);
  }
  return 0;
}

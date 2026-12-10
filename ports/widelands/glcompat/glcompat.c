/* The calls of GL/glew.h made over OpenGL ES 3.0: see there. Part of OSSys (GPL-2.0-or-later). */
#include <GLES3/gl3.h>
#include <stdlib.h>
#include <string.h>

#define GL_INTENSITY 0x8049

GLboolean glewExperimental = GL_FALSE;

GLenum glewInit(void) { return 0; }

const GLubyte *glewGetErrorString(GLenum error) {
  return (const GLubyte *)(error == 0 ? "No error" : "Unknown error");
}

/* --- Shaders: GLSL 1.20 as GLSL ES 1.00. --- */

void ossys_glShaderSource(GLuint shader, GLsizei count, const GLchar *const *string, const GLint *length) {
  static const char old[] = "#version 120";
  static const char now[] = "#version 100\nprecision highp float;\n";
  if (count == 1 && !length && string[0] && strncmp(string[0], old, sizeof old - 1) == 0) {
    const char *rest = string[0] + sizeof old - 1;
    char *s = malloc(sizeof now + strlen(rest));
    if (s) {
      strcpy(s, now);
      strcat(s, rest);
      const GLchar *one = s;
      glShaderSource(shader, 1, &one, NULL);
      free(s);
      return;
    }
  }
  glShaderSource(shader, count, string, length);
}

/* --- Versions: the numbers first, as desktop GL says them. --- */

const GLubyte *ossys_glGetString(GLenum name) {
  const GLubyte *s = glGetString(name);
  if (s && (name == GL_VERSION || name == GL_SHADING_LANGUAGE_VERSION)) {
    const char *p = (const char *)s;
    for (const char *skip; (skip = strncmp(p, "OpenGL ES ", 10) == 0 ? p + 10 : strncmp(p, "GLSL ES ", 8) == 0 ? p + 8 : NULL);) p = skip;
    return (const GLubyte *)p;
  }
  return s;
}

/* --- Textures: which is bound to each unit, and each one's size. --- */

static GLuint unit, bound[32];
static struct size { GLsizei w, h; } *sizes;
static GLuint nsizes;

void ossys_glActiveTexture(GLenum u) {
  unit = (u - GL_TEXTURE0) & 31;
  glActiveTexture(u);
}

void ossys_glBindTexture(GLenum target, GLuint texture) {
  if (target == GL_TEXTURE_2D) bound[unit] = texture;
  glBindTexture(target, texture);
}

void ossys_glDeleteTextures(GLsizei n, const GLuint *textures) {
  for (GLsizei i = 0; i < n; i++) {
    if (textures[i] < nsizes) sizes[textures[i]] = (struct size){0, 0};
    for (int u = 0; u < 32; u++)
      if (bound[u] == textures[i]) bound[u] = 0;
  }
  glDeleteTextures(n, textures);
}

void ossys_glTexImage2D(GLenum target, GLint level, GLint internalformat, GLsizei width, GLsizei height,
                        GLint border, GLenum format, GLenum type, const void *pixels) {
  GLuint t = bound[unit];
  if (target == GL_TEXTURE_2D && level == 0 && t) {
    if (t >= nsizes) {
      GLuint n = t + 256;
      struct size *more = realloc(sizes, n * sizeof *sizes);
      if (more) {
        memset(more + nsizes, 0, (n - nsizes) * sizeof *sizes);
        sizes = more, nsizes = n;
      }
    }
    if (t < nsizes) sizes[t] = (struct size){width, height};
  }
  if (internalformat == GL_INTENSITY) {
    /* Intensity from RGBA is the red channel, in all four. */
    unsigned char *copy = NULL;
    if (pixels && format == GL_RGBA && type == GL_UNSIGNED_BYTE && (copy = malloc((size_t)width * height * 4))) {
      const unsigned char *from = pixels;
      for (size_t i = 0, n = (size_t)width * height; i < n; i++) memset(copy + 4 * i, from[4 * i], 4);
    }
    glTexImage2D(target, level, GL_RGBA, width, height, border, GL_RGBA, GL_UNSIGNED_BYTE, copy ? copy : pixels);
    free(copy);
    return;
  }
  glTexImage2D(target, level, internalformat, width, height, border, format, type, pixels);
}

void ossys_glGetTexImage(GLenum target, GLint level, GLenum format, GLenum type, void *pixels) {
  GLuint t = bound[unit];
  if (target != GL_TEXTURE_2D || level != 0 || !t || t >= nsizes || !sizes[t].w) return;
  GLint was = 0;
  glGetIntegerv(GL_FRAMEBUFFER_BINDING, &was);
  GLuint fb;
  glGenFramebuffers(1, &fb);
  glBindFramebuffer(GL_FRAMEBUFFER, fb);
  glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, t, 0);
  glReadPixels(0, 0, sizes[t].w, sizes[t].h, format, type, pixels);
  glBindFramebuffer(GL_FRAMEBUFFER, (GLuint)was);
  glDeleteFramebuffers(1, &fb);
}

void ossys_glDrawBuffer(GLenum buffer) { (void)buffer; }

/* What Widelands wants of GLEW and of desktop OpenGL 2.1, over OpenGL ES 3.0 (OSSys's GL, on WebGL 2).
 *
 * Widelands includes <GL/glew.h> and nothing else of GL (src/graphic/gl/system_headers.h), and
 * uses OpenGL 2.1 as OpenGL ES 2 would have it, with GLSL 1.20 shaders that are GLSL ES 1.00 but
 * for their first line. So no loader is needed: this header is OpenGL ES 3's, plus GLEW's few
 * names, the enumerants ES lacks, and four calls made over ES (glcompat.c):
 *   glShaderSource   "#version 120" becomes "#version 100" with a default float precision;
 *   glGetString      GL_VERSION and GL_SHADING_LANGUAGE_VERSION without their "OpenGL ES " prefix,
 *                    so Widelands reads the numbers ("3.0", "3.00");
 *   glTexImage2D     a GL_INTENSITY texture is uploaded as RGBA with every channel the red one;
 *   glGetTexImage    read back through a framebuffer (ES has none), the size kept at upload;
 *   glDrawBuffer     GL_BACK is the only one ES has to draw to, and it is already chosen.
 * Part of OSSys (GPL-2.0-or-later); compiled into the Widelands program, a separate GPL work. */
#ifndef OSSYS_GLCOMPAT_GLEW_H
#define OSSYS_GLCOMPAT_GLEW_H

#include <GLES3/gl3.h>

/* (CMake's FindGLEW reads these.) */
#define GLEW_VERSION_MAJOR 2
#define GLEW_VERSION_MINOR 2
#define GLEW_VERSION_MICRO 0
#define GLEW_OK 0

#define GL_INTENSITY 0x8049
#define GL_ADD 0x0104
#define GL_DOUBLEBUFFER 0x0C32
#define GL_STACK_OVERFLOW 0x0503
#define GL_STACK_UNDERFLOW 0x0504
#define GL_TABLE_TOO_LARGE 0x8031

#ifdef __cplusplus
extern "C" {
#endif

extern GLboolean glewExperimental;
GLenum glewInit(void);
const GLubyte *glewGetErrorString(GLenum error);

void ossys_glShaderSource(GLuint shader, GLsizei count, const GLchar *const *string, const GLint *length);
const GLubyte *ossys_glGetString(GLenum name);
void ossys_glTexImage2D(GLenum target, GLint level, GLint internalformat, GLsizei width, GLsizei height,
                        GLint border, GLenum format, GLenum type, const void *pixels);
void ossys_glGetTexImage(GLenum target, GLint level, GLenum format, GLenum type, void *pixels);
void ossys_glBindTexture(GLenum target, GLuint texture);
void ossys_glActiveTexture(GLenum unit);
void ossys_glDeleteTextures(GLsizei n, const GLuint *textures);
void ossys_glDrawBuffer(GLenum buffer);

#ifdef __cplusplus
}
#endif

#define glShaderSource ossys_glShaderSource
#define glGetString ossys_glGetString
#define glTexImage2D ossys_glTexImage2D
#define glGetTexImage ossys_glGetTexImage
#define glBindTexture ossys_glBindTexture
#define glActiveTexture ossys_glActiveTexture
#define glDeleteTextures ossys_glDeleteTextures
#define glDrawBuffer ossys_glDrawBuffer

#endif

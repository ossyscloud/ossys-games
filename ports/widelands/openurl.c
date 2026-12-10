/* SDL_OpenURL's system half for Widelands on OSSys (OSSys's own; GPL-2.0-or-later).
 *
 * SDL's (src/misc/unix/SDL_sysurl.c) forks, then vforks, to run xdg-open. Widelands is built with -ossys-sjlj,
 * which has no Asyncify and cannot fork (ossys-cc refuses the link). Linked before libSDL2.a, this definition
 * is taken in place of SDL's object: xdg-open started by posix_spawnp and waited for, as SDL waits for its
 * first child. */
#include <errno.h>
#include <spawn.h>
#include <string.h>
#include <sys/wait.h>
#include <SDL_error.h>

extern char **environ;

int SDL_SYS_OpenURL(const char *url)
{
	char *args[] = { "xdg-open", (char *)url, NULL };
	pid_t pid;
	int status, e = posix_spawnp(&pid, args[0], NULL, NULL, args, environ);
	if (e != 0) return SDL_SetError("xdg-open could not be started: %s", strerror(e));
	while (waitpid(pid, &status, 0) < 0)
		if (errno != EINTR) return SDL_SetError("xdg-open could not be waited for: %s", strerror(errno));
	if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) return SDL_SetError("xdg-open reported error or failed to launch");
	return 0;
}

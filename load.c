// Loads each library given and tells the error of the loader
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv)
{
	int failed = 0;
	for (int i = 1; i < argc; i++)
	{
		void *lib = dlopen(argv[i], RTLD_NOW | RTLD_LOCAL);
		printf("%s %s\n", lib ? "ok    " : "FAILED", lib ? argv[i] : dlerror());
		failed += !lib;
	}
	fflush(stdout);
	_Exit(failed != 0);
}

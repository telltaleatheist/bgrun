// Test program: asks for fullscreen, raises the window, opens audio, draws a magenta frame.
#include <SDL3/SDL.h>
#include <stdlib.h>
#include <string.h>
int main(int argc, char **argv) {
    int ms = argc > 1 ? atoi(argv[1]) : 6000;
    SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO);
    int nofs = argc > 2 && !strcmp(argv[2], "nofs");  // nofs: no fullscreen, no raise
    SDL_Window *w = SDL_CreateWindow("sdltest", 640, 400, nofs ? 0 : SDL_WINDOW_FULLSCREEN | SDL_WINDOW_ALWAYS_ON_TOP);
    if (!nofs) { SDL_SetWindowFullscreen(w, true); SDL_ShowWindow(w); SDL_RaiseWindow(w); }
    SDL_Renderer *r = SDL_CreateRenderer(w, NULL);
    SDL_AudioSpec spec = { SDL_AUDIO_F32, 1, 44100 };
    SDL_AudioStream *s = SDL_OpenAudioDeviceStream(SDL_AUDIO_DEVICE_DEFAULT_PLAYBACK, &spec, NULL, NULL);
    if (s) SDL_ResumeAudioStreamDevice(s);
    SDL_Log("sdltest: audio stream %s, driver %s", s ? "opened" : "failed", SDL_GetCurrentAudioDriver());
    Uint64 end = SDL_GetTicks() + ms;
    while (SDL_GetTicks() < end) {
        SDL_Event e; while (SDL_PollEvent(&e)) if (e.type == SDL_EVENT_QUIT) return 0;
        SDL_SetRenderDrawColor(r, 255, 0, 255, 255); SDL_RenderClear(r); SDL_RenderPresent(r);
        SDL_Delay(16);
    }
    return 0;
}

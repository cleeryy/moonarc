//
//  MoonArcStreamShim.c
//  MoonArc for macOS
//

#include "MoonArcStreamShim.h"
#include <stddef.h>

extern void moonarc_engine_stage_starting(void *engine, int stage);
extern void moonarc_engine_stage_complete(void *engine, int stage);
extern void moonarc_engine_stage_failed(void *engine, int stage, int errorCode);
extern void moonarc_engine_connected(void *engine);
extern void moonarc_engine_terminated(void *engine, int errorCode);
extern void moonarc_engine_status(void *engine, int status);
extern void moonarc_engine_hdr(void *engine, int enabled);
extern int moonarc_engine_video_setup(void *engine, int videoFormat, int width, int height, int redrawRate, int drFlags);
extern void moonarc_engine_video_start(void *engine);
extern void moonarc_engine_video_stop(void *engine);
extern void moonarc_engine_video_cleanup(void *engine);
extern int moonarc_engine_video_submit(void *engine, PDECODE_UNIT decodeUnit);
extern int moonarc_engine_audio_init(void *engine, int audioConfiguration, const POPUS_MULTISTREAM_CONFIGURATION opusConfig, int arFlags);
extern void moonarc_engine_audio_start(void *engine);
extern void moonarc_engine_audio_stop(void *engine);
extern void moonarc_engine_audio_cleanup(void *engine);
extern void moonarc_engine_audio_sample(void *engine, char *sampleData, int sampleLength);

static void *g_engine = NULL;

void moonarc_set_active_engine(void *engine) {
    g_engine = engine;
}

static void cl_stage_starting(int stage) { if (g_engine) moonarc_engine_stage_starting(g_engine, stage); }
static void cl_stage_complete(int stage) { if (g_engine) moonarc_engine_stage_complete(g_engine, stage); }
static void cl_stage_failed(int stage, int errorCode) { if (g_engine) moonarc_engine_stage_failed(g_engine, stage, errorCode); }
static void cl_connection_started(void) { if (g_engine) moonarc_engine_connected(g_engine); }
static void cl_connection_terminated(int errorCode) { if (g_engine) moonarc_engine_terminated(g_engine, errorCode); }
static void cl_status_update(int status) { if (g_engine) moonarc_engine_status(g_engine, status); }
static void cl_set_hdr_mode(bool enabled) { if (g_engine) moonarc_engine_hdr(g_engine, enabled ? 1 : 0); }

static int dr_setup(int videoFormat, int width, int height, int redrawRate, void *context, int drFlags) {
    (void)context;
    return g_engine ? moonarc_engine_video_setup(g_engine, videoFormat, width, height, redrawRate, drFlags) : -1;
}
static void dr_start(void) { if (g_engine) moonarc_engine_video_start(g_engine); }
static void dr_stop(void) { if (g_engine) moonarc_engine_video_stop(g_engine); }
static void dr_cleanup(void) { if (g_engine) moonarc_engine_video_cleanup(g_engine); }
static int dr_submit(PDECODE_UNIT du) { return g_engine ? moonarc_engine_video_submit(g_engine, du) : DR_OK; }

static int ar_init(int audioConfiguration, const POPUS_MULTISTREAM_CONFIGURATION opusConfig, void *context, int arFlags) {
    (void)context;
    return g_engine ? moonarc_engine_audio_init(g_engine, audioConfiguration, opusConfig, arFlags) : -1;
}
static void ar_start(void) { if (g_engine) moonarc_engine_audio_start(g_engine); }
static void ar_stop(void) { if (g_engine) moonarc_engine_audio_stop(g_engine); }
static void ar_cleanup(void) { if (g_engine) moonarc_engine_audio_cleanup(g_engine); }
static void ar_sample(char *sampleData, int sampleLength) {
    if (g_engine) moonarc_engine_audio_sample(g_engine, sampleData, sampleLength);
}

void moonarc_install_callbacks(CONNECTION_LISTENER_CALLBACKS *cl,
                               DECODER_RENDERER_CALLBACKS *dr,
                               AUDIO_RENDERER_CALLBACKS *ar) {
    LiInitializeConnectionCallbacks(cl);
    cl->stageStarting = cl_stage_starting;
    cl->stageComplete = cl_stage_complete;
    cl->stageFailed = cl_stage_failed;
    cl->connectionStarted = cl_connection_started;
    cl->connectionTerminated = cl_connection_terminated;
    cl->connectionStatusUpdate = cl_status_update;
    cl->setHdrMode = cl_set_hdr_mode;

    LiInitializeVideoCallbacks(dr);
    dr->setup = dr_setup;
    dr->start = dr_start;
    dr->stop = dr_stop;
    dr->cleanup = dr_cleanup;
    dr->submitDecodeUnit = dr_submit;
    dr->capabilities = CAPABILITY_REFERENCE_FRAME_INVALIDATION_HEVC;

    LiInitializeAudioCallbacks(ar);
    ar->init = ar_init;
    ar->start = ar_start;
    ar->stop = ar_stop;
    ar->cleanup = ar_cleanup;
    ar->decodeAndPlaySample = ar_sample;
    ar->capabilities = CAPABILITY_SUPPORTS_ARBITRARY_AUDIO_DURATION;
}

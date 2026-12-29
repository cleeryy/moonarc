//
//  MoonArcStreamShim.h
//  MoonArc for macOS
//
//  Installs C callbacks that forward moonlight-common-c events to the active
//  Swift StreamEngine (single connection at a time).
//

#ifndef MOONARC_STREAM_SHIM_H
#define MOONARC_STREAM_SHIM_H

#include "Limelight.h"

#ifdef __cplusplus
extern "C" {
#endif

void moonarc_install_callbacks(CONNECTION_LISTENER_CALLBACKS *cl,
                               DECODER_RENDERER_CALLBACKS *dr,
                               AUDIO_RENDERER_CALLBACKS *ar);
void moonarc_set_active_engine(void *engine);

#ifdef __cplusplus
}
#endif

#endif /* MOONARC_STREAM_SHIM_H */

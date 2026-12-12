// LiveKit's WebRTC lacks libwebrtc-wrapper's custom_audio_source patch, so
// this stubs its audio transport
#ifndef INTERNAL_CUSTOM_AUDIO_TRANSPORT_STATE_H_
#define INTERNAL_CUSTOM_AUDIO_TRANSPORT_STATE_H_

#include "api/ref_count.h"
#include "call/audio_sender.h"

namespace webrtc {

class CustomAudioTransportImpl {
 public:
  void AddAudioSender(AudioSender*) {}
  void RemoveAudioSender(AudioSender*) {}
};

class CustomAudioTransportFactory : public RefCountInterface {
 public:
  CustomAudioTransportImpl* audio_transport_impl() { return nullptr; }
};

}  // namespace webrtc

#endif

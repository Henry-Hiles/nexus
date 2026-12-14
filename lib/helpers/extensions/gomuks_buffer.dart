import "dart:convert";
import "dart:ffi";

import "package:nexus/src/third_party/gomuks.g.dart";

extension GomuksOwnedBufferToX on GomuksOwnedBuffer {
  dynamic toJsonAndFree() {
    try {
      if (base == nullptr || length <= 0) return null;
      return jsonUtf8Decoder.convert(base.asTypedList(length));
    } finally {
      GomuksFreeBuffer(this);
    }
  }

  static final jsonUtf8Decoder = utf8.decoder.fuse(json.decoder);
}

extension JsonToGomuksBuffer on Map<String, dynamic> {
  GomuksOwnedBuffer toGomuksOwnedBuffer() {
    final bytes = JsonUtf8Encoder().convert(this);
    final buffer = GomuksAllocBuffer(bytes.length);
    buffer.base.asTypedList(bytes.length).setAll(0, bytes);
    return buffer;
  }

  Pointer<GomuksBorrowedBuffer> toGomuksBufferPtr(Allocator allocator) {
    final bytes = JsonUtf8Encoder().convert(this);

    final dataPtr = allocator<Uint8>(bytes.length);
    dataPtr.asTypedList(bytes.length).setAll(0, bytes);

    return allocator<GomuksBorrowedBuffer>()
      ..ref.base = dataPtr
      ..ref.length = bytes.length;
  }
}

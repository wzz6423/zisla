# SFace model

Zisla converts live face crops to 128-value embeddings on-device using the OpenCV Zoo SFace model contributed by Yaoyao Zhong. This bundle is the FP16 Core ML conversion of face_recognition_sface_2021dec.onnx, pinned to OpenCV Zoo commit 48b10fa505aeb51fbd127fc60a5c660040e823b7. [Model and license](https://github.com/opencv/opencv_zoo/tree/48b10fa505aeb51fbd127fc60a5c660040e823b7/models/face_recognition_sface).

The ONNX source has SHA-256 0ba9fbfa01b5270c96627c4ef784da859931e02f04419c829e83484087c34e79. Use Python 3.12 with coremltools 9.0 and onnx 1.23.2 to convert it. Download the original ONNX model, then run python mac/Scripts/convert-face-model.py with the ONNX path and the destination .mlpackage path. Zisla builds from this reviewed snapshot and needs no model download at build time or runtime.

The model uses the [Apache License 2.0](../ThirdPartyLicenses/OpenCV-Zoo-SFace.txt).

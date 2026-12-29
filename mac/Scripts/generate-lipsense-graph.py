"""Rebuild the weight-free CNVSRC 2025 inference graph with torch 2.9.1 and onnx 1.19.1."""

import argparse
import hashlib
import math
from pathlib import Path

import onnx
from onnx import TensorProto, helper
import torch
from torch._subclasses.fake_tensor import FakeTensorMode


WEIGHTS = "model_avg_cncvs_2_3_cnvsrc.pth"
SHA256 = "577cd9558eea111683a406bc25d69c7161cdb79534c2273fc0d0f044c356231c"


def build(checkpoint):
    with checkpoint.open("rb") as source:
        if hashlib.file_digest(source, "sha256").hexdigest() != SHA256:
            raise ValueError("External tensor offsets require the pinned CNVSRC 2025 checkpoint")
    with FakeTensorMode():
        state = torch.load(checkpoint, weights_only=True, map_location="cpu", mmap=True)

    nodes, tensors = [], {}

    def weight(name):
        value = state[name]
        if value.dtype != torch.float32 or not value.is_contiguous() or value.storage_offset():
            raise ValueError(name)
        tensor = TensorProto(name=name, dims=value.shape, data_type=TensorProto.FLOAT,
                             data_location=TensorProto.EXTERNAL)
        tensor.external_data.add(key="location", value=WEIGHTS)
        tensor.external_data.add(key="offset", value=str(value.untyped_storage()._checkpoint_offset))
        tensor.external_data.add(key="length", value=str(value.numel() * value.element_size()))
        tensors[name] = tensor
        return name

    def constant(values, dtype=TensorProto.INT64):
        name = f"constant{len(tensors)}"
        shape = [len(values)] if isinstance(values, list) else []
        tensors[name] = helper.make_tensor(name, dtype, shape, values if shape else [values])
        return name

    def op(kind, *inputs, **attrs):
        output = f"{kind}{len(nodes)}"
        nodes.append(helper.make_node(kind, inputs, [output], **attrs))
        return output

    def reshape(value, *shape):
        return op("Reshape", value, constant(list(shape)))

    def linear(value, name):
        inputs = [value, weight(name + ".weight")]
        if name + ".bias" in state:
            inputs.append(weight(name + ".bias"))
        return op("Gemm", *inputs, transB=1)

    def batch_norm(value, name):
        fields = ("weight", "bias", "running_mean", "running_var")
        return op("BatchNormalization", value, *(weight(name + "." + field) for field in fields))

    def norm(value, name):
        return op("LayerNormalization", value, weight(name + ".weight"), weight(name + ".bias"), epsilon=1e-12)

    def swish(value):
        return op("Mul", value, op("Sigmoid", value))

    front = "encoder.frontend."
    video = op("Conv", "video", weight(front + "frontend3D.0.weight"), strides=[1, 2, 2], pads=[2, 3, 3] * 2)
    video = swish(batch_norm(video, front + "frontend3D.1"))
    video = op("MaxPool", video, kernel_shape=[1, 3, 3], strides=[1, 2, 2], pads=[0, 1, 1] * 2)
    video = reshape(op("Transpose", video, perm=[0, 2, 1, 3, 4]), -1, 64, 22, 22)
    for stage in range(1, 5):
        for block in range(2):
            name = f"{front}trunk.layer{stage}.{block}."
            stride = 2 if stage > 1 and block == 0 else 1
            skip = video
            if stride == 2:
                skip = op("Conv", video, weight(name + "downsample.0.weight"), strides=[2, 2])
                skip = batch_norm(skip, name + "downsample.1")
            video = op("Conv", video, weight(name + "conv1.weight"), pads=[1] * 4, strides=[stride] * 2)
            video = swish(batch_norm(video, name + "bn1"))
            video = op("Conv", video, weight(name + "conv2.weight"), pads=[1] * 4)
            video = swish(op("Add", batch_norm(video, name + "bn2"), skip))

    features = op("Flatten", op("GlobalAveragePool", video))
    features = op("Mul", linear(features, "encoder.embed.0"), constant(math.sqrt(768), TensorProto.FLOAT))
    frames = op("Gather", op("Shape", features), constant(0))
    end = op("Sub", frames, constant(1))
    steps = op("Range", end, op("Neg", frames), constant(-1))
    frequencies = torch.exp(torch.arange(0, 768, 2, dtype=torch.float32) * (-math.log(10000) / 768))
    phases = op("Mul", reshape(op("Cast", steps, to=TensorProto.FLOAT), -1, 1),
                constant(frequencies.tolist(), TensorProto.FLOAT))
    waves = [reshape(op(kind, phases), -1, 384, 1) for kind in ("Sin", "Cos")]
    positions = reshape(op("Concat", *waves, axis=2), -1, 768)
    indices = op("Range", constant(0), frames, constant(1))
    relative = op("Add", op("Sub", end, reshape(indices, -1, 1)), indices)
    index_shape = op("Concat", constant([12]), op("Shape", relative), axis=0)
    offsets = op("Expand", relative, index_shape)
    half = constant(0.5, TensorProto.FLOAT)
    scale = constant(1 / math.sqrt(64), TensorProto.FLOAT)

    def feed_forward(value, prefix, suffix):
        projected = norm(value, prefix + "norm_ff" + suffix)
        name = prefix + "feed_forward" + suffix
        hidden = op("Relu", linear(projected, name + ".w_1"))
        return op("Add", value, op("Mul", linear(hidden, name + ".w_2"), half))

    def heads(value, perm):
        return op("Transpose", reshape(value, -1, 12, 64), perm=perm)

    for index in range(12):
        prefix = f"encoder.encoders.{index}."
        features = feed_forward(features, prefix, "_macaron")
        inputs = norm(features, prefix + "norm_mha")
        attention = prefix + "self_attn."
        query = reshape(linear(inputs, attention + "linear_q"), -1, 12, 64)
        keys = heads(linear(inputs, attention + "linear_k"), [1, 2, 0])
        values = heads(linear(inputs, attention + "linear_v"), [1, 0, 2])
        positional = heads(linear(positions, attention + "linear_pos"), [1, 2, 0])
        content_q = op("Transpose", op("Add", query, weight(attention + "pos_bias_u")), perm=[1, 0, 2])
        position_q = op("Transpose", op("Add", query, weight(attention + "pos_bias_v")), perm=[1, 0, 2])
        shifted = op("GatherElements", op("MatMul", position_q, positional), offsets, axis=2)
        scores = op("Mul", op("Add", op("MatMul", content_q, keys), shifted), scale)
        context = op("MatMul", op("Softmax", scores, axis=-1), values)
        context = reshape(op("Transpose", context, perm=[1, 0, 2]), -1, 768)
        features = op("Add", features, linear(context, attention + "linear_out"))

        conv = prefix + "conv_module."
        channels = reshape(op("Transpose", norm(features, prefix + "norm_conv")), 1, 768, -1)
        gates = op("Conv", channels, weight(conv + "pointwise_cov1.weight"), weight(conv + "pointwise_cov1.bias"))
        left, right = f"left{index}", f"right{index}"
        nodes.append(helper.make_node("Split", [gates], [left, right], axis=1))
        gated = op("Mul", left, op("Sigmoid", right))
        filtered = op("Conv", gated, weight(conv + "depthwise_conv.weight"),
                      weight(conv + "depthwise_conv.bias"), group=768, pads=[15, 15])
        activated = swish(batch_norm(filtered, conv + "norm"))
        output = op("Conv", activated, weight(conv + "pointwise_cov2.weight"), weight(conv + "pointwise_cov2.bias"))
        features = op("Add", features, op("Transpose", reshape(output, 768, -1)))
        features = norm(feed_forward(features, prefix, ""), prefix + "norm_final")

    logits = linear(norm(features, "encoder.after_norm"), "ctc.ctc_lo")
    nodes.append(helper.make_node("LogSoftmax", [logits], ["log_probs"], axis=-1))
    graph = helper.make_graph(
        nodes, "LipSenseMandarin",
        [helper.make_tensor_value_info("video", TensorProto.FLOAT, [1, 1, "frames", 88, 88])],
        [helper.make_tensor_value_info("log_probs", TensorProto.FLOAT, ["frames", 4470])],
        initializer=list(tensors.values()),
    )
    return helper.make_model(graph, opset_imports=[helper.make_opsetid("", 17)], ir_version=9)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("checkpoint", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.write_bytes(build(args.checkpoint).SerializeToString())

#!/usr/bin/env python3
"""Convert the pinned OpenCV Zoo SFace ONNX model to the bundled Core ML format."""

import argparse
import hashlib
from pathlib import Path

import coremltools as ct
from coremltools.converters.mil import Builder as mb
import onnx
from onnx import numpy_helper


SFACE_SHA256 = "0ba9fbfa01b5270c96627c4ef784da859931e02f04419c829e83484087c34e79"


def convert(source, destination):
    if hashlib.sha256(source.read_bytes()).hexdigest() != SFACE_SHA256:
        raise ValueError("The ONNX file does not match the pinned OpenCV Zoo model.")

    graph = onnx.load(source).graph
    weights = {item.name: numpy_helper.to_array(item) for item in graph.initializer}

    @mb.program(input_specs=[mb.TensorSpec(shape=(1, 3, 112, 112))], opset_version=ct.target.macOS14)
    def network(face):
        values = {"data": face, **weights}
        for node in graph.node:
            inputs = [values[name] for name in node.input]
            attributes = {attr.name: onnx.helper.get_attribute_value(attr) for attr in node.attribute}
            name = "embedding" if node.output[0] == "fc1" else node.output[0].lstrip("_")
            match node.op_type:
                case "Sub":
                    output = mb.sub(x=inputs[0], y=inputs[1], name=name)
                case "Mul":
                    output = mb.mul(x=inputs[0], y=inputs[1], name=name)
                case "Conv":
                    top, left, bottom, right = attributes["pads"]
                    output = mb.conv(
                        x=inputs[0], weight=inputs[1],
                        strides=attributes["strides"], dilations=attributes["dilations"],
                        groups=attributes["group"], pad_type="custom", pad=[top, bottom, left, right],
                        name=name,
                    )
                case "BatchNormalization":
                    data, gamma, beta, mean, variance = inputs
                    epsilon = attributes["epsilon"]
                    if len(data.shape) == 2:
                        # Core ML batch normalization requires at least three axes.
                        scale = gamma / (variance + epsilon) ** 0.5
                        output = mb.add(x=mb.mul(x=data, y=scale), y=beta - mean * scale, name=name)
                    else:
                        output = mb.batch_norm(x=data, gamma=gamma, beta=beta, mean=mean, variance=variance,
                                               epsilon=epsilon, name=name)
                case "PRelu":
                    output = mb.prelu(x=inputs[0], alpha=inputs[1].reshape(-1), name=name)
                case "Dropout":
                    output = inputs[0]
                case "Flatten":
                    output = mb.flatten2d(x=inputs[0], axis=1, name=name)
                case "Gemm":
                    assert attributes == {"alpha": 1.0, "beta": 1.0, "transA": 0, "transB": 1}
                    output = mb.linear(x=inputs[0], weight=inputs[1], bias=inputs[2], name=name)
                case unknown:
                    raise ValueError(f"Unsupported SFace operation: {unknown}")
            values[node.output[0]] = output
        return values["fc1"]

    model = ct.convert(
        network, source="milinternal",
        inputs=[ct.ImageType(name="face", shape=(1, 3, 112, 112), color_layout=ct.colorlayout.RGB)],
        minimum_deployment_target=ct.target.macOS14, compute_precision=ct.precision.FLOAT16,
    )
    model.short_description = "OpenCV Zoo SFace face embedding, converted from ONNX to FP16 Core ML."
    model.author = "Yaoyao Zhong and OpenCV Zoo"
    model.license = "Apache-2.0"
    model.save(destination)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    convert(args.source, args.destination)

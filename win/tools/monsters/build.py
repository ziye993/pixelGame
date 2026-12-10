"""Build one monster: blender -b --factory-startup -P build.py -- <kind> <out_dir>
kind: heavy | hound | flyer"""
import importlib
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import blockkit  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:]
module = importlib.import_module(argv[0])
blockkit.build(module.build_model(), argv[1])

# dialogue-rl

Li et al. 2016's multi-turn dialogue rewards, rebuilt with the modern method: a transformer pretrained on dialogue, PPO with a KL penalty, DPO as the comparison, and hierarchical multi-turn RL (ArCHer) as a stretch goal. Everything runs on a hand-written C++/CUDA engine with multi-GPU and multi-node data-parallel training. The 2016 LSTM pipeline is reproduced as the baseline.

- Anchor paper: Li et al. 2016, [Deep Reinforcement Learning for Dialogue Generation](https://arxiv.org/abs/1606.01541)
- Original 2019 implementation (Springboard capstone): [kc3/Springboard @ v0-springboard-2019 / capstone_2](https://github.com/kc3/Springboard/tree/v0-springboard-2019/capstone_2)

**Status:** week 0, repository scaffold.

## Layout

```
engine/            C++20 / CUDA engine (kernels, training, inference, NCCL), GoogleTest
src/dialogue_rl/   Python package: PyTorch reference, data pipeline, evaluation, bindings
tests/             Python tests
serve/  infra/     Lambda serving, Terraform
notes/  results/   Weekly notes, generated results
```

## Develop

```bash
uv sync
uv run pre-commit install
make test          # Python tests (uv run pytest)
make test-engine   # build engine/ into build/ and run ctest; GPU tests skip without a GPU
```

`make test-engine` uses Ninja if it's installed, otherwise Make. It configures `build/` only the first time; delete `build/` to reconfigure.

## License

MIT

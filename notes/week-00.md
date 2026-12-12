# Definitions (§3)

- **State** $[p_i, q_i]$: the previous two turns of the dialogue, encoded together.
- **Action** $a$: the reply to generate, a token sequence of any length (so the action space is effectively infinite).
- **Policy** $p_{RL}(a \mid p_i, q_i)$: the seq2seq model's distribution over replies, initialized from the pretrained model.
- **Reward** $r$: the weighted sum of the three rewards below, observed when a reply is finished.

# Three Rewards Mentioned in the Paper

## Ease of Answering

The first reward tests whether the generated response $a$ is easy to respond to, i.e., whether it encourages further turns instead of ending the conversation. The paper identifies a list of dull responses that typically end a conversation (e.g., "I don't know what you are talking about"). These 8 statements form the set $\mathbb{S}$ with cardinality $N_{\mathbb{S}}$; $N_s$ denotes the number of tokens in a dull response $s$. The reward is the negative length-normalized log-likelihood of the dull responses under the forward seq2seq model:

$$
r_1 = -\frac{1}{N_{\mathbb{S}}} \sum_{s \in \mathbb{S}} \frac{1}{N_s} \log p_{\text{seq2seq}}(s \mid a)
$$

## Information Flow

This reward penalizes an agent for repeating itself: it measures how similar the agent's current response is to its own previous response. It is the negative log of the cosine similarity between the encoder hidden states $h_{p_i}$ and $h_{p_{i+1}}$ of two consecutive turns by the same agent:

$$
r_2 = -\log \cos\left(h_{p_i}, h_{p_{i+1}}\right) = -\log \frac{h_{p_i} \cdot h_{p_{i+1}}}{\lVert h_{p_i} \rVert \, \lVert h_{p_{i+1}} \rVert}
$$

**Which model computes $h$:** the paper only says "the encoder". In our build, $h$ comes from the **frozen pretrained (reference) model**, not the policy being trained. If the policy produced its own $h$, it could raise $r_2$ by pushing its representations apart without saying anything new. Our decoder-only transformer has no separate encoder, so $h$ is the mean of the final-layer hidden states over the reply's tokens.

**Numerical edge case:** cosine similarity can be $\le 0$, where $-\log\cos$ is undefined. Implement it as $-\log(\max(\cos, \epsilon))$ with $\epsilon \approx 10^{-6}$, or rescale to $-\log\big((1 + \cos)/2\big)$, which stays in $[0, \infty)$ over the whole range. Decide in week 5 and log the raw cosine as well.

## Semantic Coherence

This reward ensures the response is coherent and appropriate given the context, not just novel or easy to answer. It measures the mutual information between the response $a$ and the previous two turns $p_i, q_i$: the length-normalized log probability of $a$ given $p_i$ and $q_i$, plus the length-normalized log probability of predicting $q_i$ given $a$ under the backward model:

$$
r_3 = \frac{1}{N_a} \log p_{\text{seq2seq}}(a \mid q_i, p_i) + \frac{1}{N_{q_i}} \log p^{\text{backward}}_{\text{seq2seq}}(q_i \mid a)
$$

where $p^{\text{backward}}_{\text{seq2seq}}$ is a separately trained backward model (a seq2seq model with sources and targets swapped).

## Total Reward

The reward for an action $a$ is a weighted sum of the three rewards (the paper writes this as $r(a, [p_i, q_i])$ in Eq. 4 and as $R$ in Section 4.3), with $\lambda_1 + \lambda_2 + \lambda_3 = 1$. A reward is observed when the agent reaches the end of each sentence:

$$
R(a, [p_i, q_i]) = \lambda_1 r_1 + \lambda_2 r_2 + \lambda_3 r_3, \qquad \lambda_1 = 0.25,\ \lambda_2 = 0.25,\ \lambda_3 = 0.5
$$

# Multi-turn Simulation — Key Steps

## Supervised Learning (4.1)

Train an attention seq2seq model with MLE on roughly 80 million OpenSubtitles source–target pairs (the two previous turns concatenated as the source, the next turn as the target). This provides the initialization for response generation.

## Mutual Information Policy Tuning (4.2)

Initialize the policy $p_{RL}$ from the pre-trained forward model $p_{\text{seq2seq}}(a \mid p_i, q_i)$. For a context $[p_i, q_i]$, sample candidate responses $\hat{a} \sim p_{RL}$ and score each with the mutual information $m(\hat{a}, [p_i, q_i])$, given as a reward at the end of the sequence. The score comes from the pre-trained forward model $p_{\text{seq2seq}}(a \mid p_i, q_i)$ and the backward model $p^{\text{backward}}_{\text{seq2seq}}(q_i \mid a)$.

Update the parameters $\theta$ with SGD using:

- **Curriculum learning:** use the MLE loss for the first $L$ of $T$ tokens and RL for the remaining $T - L$, gradually annealing $L \to 0$.
- **Baseline:** a separate network $b$, taking the generated target and the initial source as inputs, to reduce variance.

$$
\nabla J(\theta) = \nabla \log p_{RL}(\hat{a} \mid [p_i, q_i]) \, \big[ m(\hat{a}, [p_i, q_i]) - b \big]
$$

## Two-Agent Dialogue Simulation (4.3)

Initialize $p_{RL}$ from the mutual information model. Simulate alternating turns between two virtual agents, starting from a message in the dataset. The state $[p_i, q_i]$ (the two previous turns) is encoded, and the response is decoded from it. Maximize the expected cumulative reward over the sequence of actions $a_{1:T}$:

$$
J_{RL}(\theta) = \mathbb{E}_{p_{RL}(a_{1:T})}\left[\sum_{i=1}^{T} R(a_i, [p_i, q_i])\right]
$$

via the policy gradient:

$$
\nabla J_{RL}(\theta) \approx \sum_{i} \nabla \log p(a_i \mid p_i, q_i) \sum_{i=1}^{T} R(a_i, [p_i, q_i])
$$

where the turn reward $R(a_i, [p_i, q_i])$ is the weighted sum from [Total Reward](#total-reward).

**Weakness of this update:** every turn's log-probability gradient is multiplied by the **same whole-episode return** $\sum_{i=1}^{T} R_i$: no discounting and no per-turn credit. A good reply at turn 4 is pushed down if turn 1 was dull, and a dull reply is pushed up if later turns were good. The estimate is unbiased but very noisy. Two later fixes target exactly this:

- **PPO:** per-turn advantages $A_i = G_i - V(s_i)$, where $G_i$ is the reward-to-go from turn $i$ and $V$ is a learned value baseline, plus clipping and a KL penalty.
- **ArCHer (stretch):** an utterance-level critic that learns which turns actually caused the later reward.

## Worked Example (4.3)

**Setup.** One policy network $p_{RL}$ is shared by both agents: A and B are the same model taking turns. The episode starts from a real message from the dataset. Each turn's state is $[p_i, q_i]$: what this agent said last time, and what the other agent just said.

**One simulated episode ($T = 3$ generated replies).** The starting message is "How old are you?", treated as B's line. Reward values are illustrative, with realistic signs.

| Turn | Speaker | State $[p_i, q_i]$ | Sampled reply $a_i$ | $r_1$ | $r_2$ | $r_3$ | $R_i = .25r_1 + .25r_2 + .5r_3$ |
|---|---|---|---|---|---|---|---|
| 1 | A | [—, "How old are you?"] | "I'm 16. Why do you ask?" | 1.2 | 0.4 | 0.6 | **0.70** |
| 2 | B | ["How old are you?", "I'm 16. Why…?"] | "You look older. Do you drive?" | 1.0 | 0.8 | 0.2 | **0.55** |
| 3 | A | ["I'm 16. Why…?", "You look older…"] | "I don't know what you're talking about." | −2.0 | 0.6 | −0.4 | **−0.55** |

Where turn 3's rewards come from:

- $r_1 = -2.0$: after "I don't know what you're talking about", the forward model finds the dull replies very likely, so their negative log-likelihood is strongly negative.
- $r_2 = 0.6$: A's turn-3 reply is fairly different from A's turn-1 reply, so information flow is fine.
- $r_3 = -0.4$: a weak reply to "Do you drive?", and the backward model struggles to reconstruct that question from it.

**The paper's update.** The episode return is $0.70 + 0.55 - 0.55 = 0.70$, and Eq. 6 multiplies every turn's gradient by it:

$$
\nabla J \approx 0.70\,\nabla \log p(a_1 \mid s_1) + 0.70\,\nabla \log p(a_2 \mid s_2) + 0.70\,\nabla \log p(a_3 \mid s_3)
$$

Each $\nabla \log p(a_i \mid s_i)$ is the sum over the reply's tokens of $\nabla \log p(\text{token} \mid \text{earlier tokens}, s_i)$, so the update makes the whole sampled reply more likely in that state, scaled by 0.70.

**The problem.** Turn 3, the dull reply that ends the conversation, gets the same $+0.70$ push as the two good turns, because the episode as a whole was positive. Across many episodes this averages out (a dull reply also lowers the return of the episodes it appears in), so the estimate is unbiased, but it is noisy and needs many more samples.

**Reward-to-go with a baseline (what PPO uses).** Credit each turn only with rewards from itself onward, $G_i$, minus a learned estimate of how well that state usually goes, $V(s_i)$:

| Turn | $G_i$ (reward-to-go) | $V(s_i)$ (illustrative) | Advantage $A_i = G_i - V(s_i)$ | Effect |
|---|---|---|---|---|
| 1 | $0.70 + 0.55 - 0.55 = 0.70$ | 0.30 | **+0.40** | Reply made more likely |
| 2 | $0.55 - 0.55 = 0.00$ | 0.10 | **−0.10** | Roughly neutral |
| 3 | $-0.55$ | 0.05 | **−0.60** | Dull reply made less likely |

The dull reply is now pushed down within this episode. PPO adds two more pieces: **clipping**, so no single update moves a reply's probability too far, and a **per-token KL penalty** against the pretrained model, so the policy can't drift into ungrammatical text that happens to score well.

**Five candidates and the curriculum.** The paper samples 5 candidate replies per turn, so a simulation branches like a tree: 5, 25, 125, … paths. That exponential growth is why it starts with 2-turn simulations and extends to 5. Our PPO version samples one reply per turn per dialogue and runs many dialogues in parallel, so cost grows linearly with the number of turns.

**What remains (ArCHer).** Reward-to-go still credits earlier turns with later rewards by a fixed rule. ArCHer learns an utterance-level critic of how good a conversation state is, given everything that follows. That lets it judge, for example, that the turn-2 question "Do you drive?" set up the turn-3 failure.

## Multi-Turn Curriculum Learning (4.4)

Start by simulating 2 turns and gradually increase the number of simulated turns, up to a maximum of 5, because the number of candidates to examine grows exponentially with the size of the candidate list. Five candidate responses are generated at each step of the simulation.

# Reward Hacking (revisit in week 17)

Ways a policy could raise each reward without producing better dialogue:

1. **Ease of answering ($r_1$), the most hackable:**
   - Append a question to every reply: dull answers become unlikely after a question.
   - Produce dull replies that aren't close to any of the 8 phrases in $\mathbb{S}$ (for example "Whatever you say."). $r_1$ only penalizes the listed ones.
2. **Information flow ($r_2$):**
   - Topic jumping: an unrelated reply is maximally dissimilar to the agent's previous turn.
   - Lag-1 blind spot: $r_2$ only compares the agent's last two turns, so repeating content from two or more turns back goes unpenalized.
3. **Semantic coherence ($r_3$), harder but not immune:**
   - Topic jumps are penalized, because the backward model can't predict $q_i$ from an unrelated reply.
   - **Echoing:** repeating or lightly paraphrasing $q_i$ scores well in both directions. The forward model finds it plausible, and the backward model easily predicts $q_i$ from it. A KL penalty alone won't stop this; check for it in week 17 (for example, the n-gram overlap between $a$ and $q_i$).

# PyTorch Basics (I-6)

## Exercise 1: strides and contiguity

```python
import torch

t = torch.arange(12).reshape(3, 4)
tt = t.T

print(t.shape, t.stride(), t.is_contiguous())  # [3, 4] (4, 1) True
print(tt.shape, tt.stride(), tt.is_contiguous())  # [4, 3] (1, 4) False
print(t.data_ptr() == tt.data_ptr())  # True: same memory
```

A tensor is a flat block of memory plus instructions for reading it. The **stride** says how many elements to skip in memory to move one step along each dimension:

```
memory: 0 1 2 3 4 5 6 7 8 9 10 11

t   stride (4, 1): next row = skip 4, next column = skip 1
tt  stride (1, 4): next row = skip 1, next column = skip 4
```

Element `[i, j]` is at position `i * stride[0] + j * stride[1]`. For example, `t[1, 2]` is at 1×4 + 2×1 = 6, and `tt[2, 1]` is at 2×1 + 1×4 = 6, the same element.

So **transposing moves no data; it just swaps the shape and strides**. `tt` isn't contiguous because reading it row by row (0, 4, 8, 1, ...) jumps around in memory.

This matters because `tt.view(12)` raises an error: no single stride can describe that order. `tt.reshape(12)` works by copying, as does `tt.contiguous().view(12)`.

## Exercise 2: calling `.backward()` twice

**Trigger the error:**

```python
x = torch.tensor([1.0, 2.0, 3.0])
w = torch.tensor([0.5, 0.5, 0.5], requires_grad=True)

loss = ((w * x) ** 2).sum()
loss.backward()
loss.backward()  # RuntimeError
```

> Trying to backward through the graph a second time (or directly access saved tensors after they have already been freed). Saved intermediate values of the graph are freed when you call .backward() or autograd.grad(). Specify retain_graph=True if you need to backward through the graph a second time...

**Fix it:**

```python
w.grad = None  # clear the gradient from the first attempt
loss = ((w * x) ** 2).sum()  # rebuild the graph

loss.backward(retain_graph=True)
print(w.grad)  # [1., 4., 9.]
loss.backward()
print(w.grad)  # [2., 8., 18.]
```

The second result is doubled because `.backward()` **adds to** `.grad` rather than replacing it. That's also why your training loop calls `optimizer.zero_grad()`.

> The forward pass saves the intermediate values that backward needs. For example, the gradient of `a ** 2` is `2a`, so autograd must keep `a`. These saved tensors can take up a lot of memory. Training normally needs only one backward pass per forward pass, since the next batch builds a new graph, so PyTorch frees them as backward runs. `retain_graph=True` keeps them for another pass, at the cost of holding that memory longer.

**Two common traps**

- **Some graphs don't raise the error:** `(a + 1).sum()` lets you call backward twice, because addition doesn't need any saved values. Use multiplication or powers for this exercise.
- **`retain_graph=True` is often the wrong fix in real training code:** this error usually means you're accidentally reusing a graph from an earlier iteration, such as an RNN hidden state you forgot to `.detach()`. It's legitimate when you really do need several backward passes, such as two losses sharing one graph. Even then, summing them and calling backward once is usually simpler.

## Check: the autograd graph

**What graph does `requires_grad` plus `.backward()` build, and when is it freed?**

The forward pass builds the graph. Its nodes are Function objects, and each result tensor's `grad_fn` points to the node that created it. `.backward()` walks the graph in reverse, and the gradients end up in `.grad` of the leaf tensors that have `requires_grad=True`. The graph's saved values are freed as backward runs, unless `retain_graph=True`.

In Exercise 2, `w` and `x` are both leaves, but only `w` gets a gradient. `x.grad` stays `None` because `x` doesn't require gradients.

**Self-Check for week 4:** what are the strides of `torch.zeros(2, 3, 4)`, and what do they become after `.permute(2, 0, 1)`?

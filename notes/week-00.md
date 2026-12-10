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

## Multi-Turn Curriculum Learning (4.4)

Start by simulating 2 turns and gradually increase the number of simulated turns, up to a maximum of 5, because the number of candidates to examine grows exponentially with the size of the candidate list. Five candidate responses are generated at each step of the simulation.

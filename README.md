# Distributed Systems on Docker and Kubernetes

Three small systems that keep working when a part of them is shut down. Each has one script that builds it, breaks it and checks the result.

| System | What gets shut down | Measured result |
|---|---|---|
| [Kubernetes cluster](kubernetes/) | One of 5 pods, during traffic | 200 of 200 requests succeeded, with client retries |
| [DNS servers](dns/) | The primary name server | Names still resolve through the secondary |
| [Replicated storage](storage/) | One of 2 storage nodes | The client still reads its file |

**Built with:** Kubernetes (kind), Helm, Docker Compose, BIND9, GlusterFS, Bash

## Kubernetes cluster

Three nodes run three web apps, all described by one Helm chart. Adding an app takes five lines in [`values.yaml`](kubernetes/chart/values.yaml).

```mermaid
flowchart LR
    U[Client] -->|blue.demo.lab| G[Gateway]
    U -->|green.demo.lab| G
    G --> B[blue, 1 pod]
    G --> N[green, 1 pod]
    C[Client in the cluster] --> S[scaled Service] --> P[5 pods on 2 worker nodes]
```

```console
$ bash kubernetes/test.sh
PASS  3 nodes ready
PASS  5 replicas spread over 2 nodes
PASS  100 requests were shared by 5 pods
PASS  pod deleted under load: 200/200 requests succeeded (client retries on)
PASS  Kubernetes restored 5 replicas
```

Routing by hostname is optional. The script checks it only if `cloud-provider-kind` is installed, and it was not for the run above.

## DNS servers

A private copy of how the Internet finds an address: each server only knows who to ask next.

```mermaid
flowchart LR
    R[Resolver with cache] -->|1| A[Root] 
    R -->|2| T[lab.]
    R -->|3| P[demo.lab. primary]
    R -.->|3, if the primary is down| S[demo.lab. secondary]
    P -->|copies its records| S
```

```console
$ bash dns/test.sh
PASS  root sends 'lab' queries to the TLD server
PASS  TLD sends 'demo.lab' queries to ns1 and ns2
PASS  secondary copied the zone and answers for it
PASS  resolver walks the tree to the answer
PASS  repeat query comes from cache (TTL dropped)
PASS  primary stopped: name still resolves
```

## Replicated storage

GlusterFS joins two nodes into shared storage. One volume keeps a copy on both nodes, for safety. The other splits files between them, for space.

```console
$ bash storage/test.sh
PASS  replicated: node1 holds the file
PASS  replicated: node2 holds the file
PASS  distributed: 20 files split as 9 + 11
PASS  node2 stopped: client still reads the file
```

## Run it

You need Docker. The Kubernetes test also needs `kind`, `kubectl` and `helm`. Each script deletes everything it created when it ends.

```sh
bash dns/test.sh
bash storage/test.sh
bash kubernetes/test.sh
```

## Limits

- All nodes are containers on one machine, so this does not survive losing that machine.
- With two storage nodes, writing during a network split can leave two different copies. A third node would prevent it.

Started from the labs of a distributed systems course at Polytechnique Montréal.

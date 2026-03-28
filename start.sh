#!/bin/bash

tmux new-session -d -s server   -x 220 -y 50
tmux send-keys -t server   "cd /home/rxqtzx-byte/Mserver/server   && chmod +x server.sh   && ./server.sh"   Enter

tmux new-session -d -s velocity -x 220 -y 50
tmux send-keys -t velocity "cd /home/rxqtzx-byte/Mserver/velocity && chmod +x velocity.sh && ./velocity.sh" Enter

tmux new-session -d -s limbo    -x 220 -y 50
tmux send-keys -t limbo    "cd /home/rxqtzx-byte/Mserver/limbo    && chmod +x limbo.sh    && ./limbo.sh"    Enter

tmux new-session -d -s stop     -x 220 -y 50
tmux send-keys -t stop     "cd /home/rxqtzx-byte/Mserver && ./stop.sh" Enter

echo "All sessions started."
tmux attach -t stop
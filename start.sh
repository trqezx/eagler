#!/bin/bash

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

tmux new-session -d -s server   -x 220 -y 50
tmux send-keys -t server   "cd $SCRIPT_DIR/server   && chmod +x server.sh   && ./server.sh"   Enter

tmux new-session -d -s velocity -x 220 -y 50
tmux send-keys -t velocity "cd $SCRIPT_DIR/velocity && chmod +x velocity.sh && ./velocity.sh" Enter

tmux new-session -d -s limbo    -x 220 -y 50
tmux send-keys -t limbo    "cd $SCRIPT_DIR/limbo    && chmod +x limbo.sh    && ./limbo.sh"    Enter

tmux new-session -d -s stop     -x 220 -y 50
tmux send-keys -t stop     "cd $SCRIPT_DIR && ./stop.sh" Enter

echo "All sessions started."
tmux attach -t stop
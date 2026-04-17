
#!/bin/bash
 
tmux new-session -d -s playit -x 220 -y 50
tmux send-keys -t playit "playit" Enter
 
echo "playit started in tmux session 'playit'."
echo "Attach with: tmux attach -t playit"
 

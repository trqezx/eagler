#!/bin/bash
trap 'exit 0' SIGINT SIGTERM
while true; do
    java -Xms4096M -Xmx4096M -jar server.jar
    [ $? -eq 0 ] && exit 0
    echo "Server crashed, restarting..."
    echo "Press CTRL + C to stop."
done

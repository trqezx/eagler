#!/bin/bash
trap 'exit 0' SIGINT SIGTERM
while true; do
    java -Xms2560M -Xmx2560M -jar velocity.jar
    [ $? -eq 0 ] && exit 0
    echo "Server crashed, restarting..."
    echo "Press CTRL + C to stop."
done
#!/bin/bash
trap 'exit 0' SIGINT SIGTERM
while true; do
    java -Xms1024M -Xmx1024M -jar limbo.jar
    [ $? -eq 0 ] && exit 0
    echo "Server crashed, restarting..."
    echo "Press CTRL + C to stop."
done
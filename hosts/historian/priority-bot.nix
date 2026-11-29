# priority_bot: the queue behind the desk display.
#
# Every two minutes it pulls what is new from the sensors (DSH session logs,
# Maildir, the other workspaces' inbox.org), classifies it with a small
# decision model, and wakes the full agent only when something looks worth
# the cost. The result is published to MQTT topic priority/board, which the
# ESP32 on the desk reads directly.
#
# The module and package live in the priority_bot repository, consumed as
# `priority-bot.nixosModules.default`.
{
  services.priorityBot = {
    enable = true;
    user = "kimb";
    interval = "*:0/2";
    environment = {
      # The local Ollama daemon serves both the decision model and the agent.
      OLLAMA_HOST = "http://localhost:11434";
      PRIORITY_MQTT_HOST = "192.168.69.167";
      PRIORITY_MQTT_TOPIC = "priority/board";
      PRIORITY_WAKE_CEILING_MIN = "15";
      PRIORITY_CONSOLIDATE_AT = "150";
    };
  };
}

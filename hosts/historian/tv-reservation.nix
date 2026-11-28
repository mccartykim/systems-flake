# TV room rota — weekday ownership with a one-day yield.
#
# Two people share the living room. Ownership is a function of the weekday,
# and the current owner can hand the rest of the day to the other person.
#
#   Rota:  Kimberly = Mon, Fri, Sat, Sun      Lily = Tue, Wed, Thu
#   Yield: owner presses their bedroom button OR the living-room button.
#          The room flips to the other person until midnight.
#
# Stored state is deliberately tiny: ONE override plus the date it applies
# to. Everything else is a template. A yield therefore expires by itself —
# no midnight automation, no cleanup job — because the override only counts
# when its stored date is today.
#
# Three ESP32 nodes mirror the result:
#   tv-living-room   LED + 12-pixel ring + button
#   tv-bed-kimberly  LED + button
#   tv-bed-lily      LED + button
#
# The living-room button cannot know who pressed it. It therefore yields
# from whoever currently owns the room, which means either person could
# yield the other's day from the living room. That is accepted on trust
# between two people; it is noted here so it is not mistaken for a bug.
{...}: let
  # ISO weekday numbers: Monday = 1 … Sunday = 7.
  # Lily takes the remaining days: Tuesday, Wednesday, Thursday.
  kimberlyDays = [1 5 6 7];

  green = [40 200 80];
  lavender = [150 110 220];
in {
  services.home-assistant.config.homeassistant.packages.tv_rota = {
    input_select.tv_yield_to = {
      name = "TV: Yield To";
      options = ["none" "kimberly" "lily"];
      icon = "mdi:swap-horizontal";
    };

    input_datetime.tv_yield_date = {
      name = "TV: Yield Date";
      has_date = true;
      has_time = false;
      icon = "mdi:calendar-arrow-right";
    };

    template = [
      {
        sensor = [
          {
            name = "TV: Rota Owner";
            unique_id = "tv_rota_owner";
            icon = "mdi:calendar-week";
            state = ''
              {{ 'kimberly' if now().isoweekday() in ${builtins.toJSON kimberlyDays} else 'lily' }}
            '';
          }
          {
            name = "TV: Yielded";
            unique_id = "tv_yielded";
            icon = "mdi:swap-horizontal";
            state = ''
              {% set y = states('input_select.tv_yield_to') %}
              {% set d = states('input_datetime.tv_yield_date') %}
              {{ 'true' if y in ['kimberly', 'lily'] and d == (now().date() | string) else 'false' }}
            '';
          }
          {
            name = "TV: Owner";
            unique_id = "tv_owner";
            icon = "mdi:account-star";
            state = ''
              {% if states('sensor.tv_yielded') == 'true' %}
                {{ states('input_select.tv_yield_to') }}
              {% else %}
                {{ states('sensor.tv_rota_owner') }}
              {% endif %}
            '';
          }
        ];
      }
    ];

    script = {
      # Paint the three LEDs and the living-room ring one colour.
      # Colours are passed as separate integers because Home Assistant
      # service data does not reliably coerce a templated list for
      # rgb_color; three templated scalars do coerce cleanly.
      tv_paint = {
        alias = "TV: paint devices";
        mode = "restart";
        fields = {
          r = {description = "Red 0-255";};
          g = {description = "Green 0-255";};
          b = {description = "Blue 0-255";};
        };
        sequence = [
          {
            action = "light.turn_on";
            target.entity_id = [
              "light.tv_living_room_led"
              "light.tv_bed_kimberly_led"
              "light.tv_bed_lily_led"
            ];
            data = {
              rgb_color = ["{{ r | int }}" "{{ g | int }}" "{{ b | int }}"];
              brightness = 153;
              effect = "None";
            };
          }
          {
            action = "light.turn_on";
            target.entity_id = "light.tv_living_room_ring";
            data = {
              rgb_color = ["{{ r | int }}" "{{ g | int }}" "{{ b | int }}"];
              brightness = 102;
            };
          }
        ];
      };

      # Resolve the owner and paint the matching colour.
      tv_push = {
        alias = "TV: paint the owner's colour";
        mode = "restart";
        sequence = [
          {
            choose = [
              {
                conditions = [
                  {
                    condition = "template";
                    value_template = "{{ states('sensor.tv_owner') == 'kimberly' }}";
                  }
                ];
                sequence = [
                  {
                    action = "script.tv_paint";
                    data = {
                      r = builtins.elemAt green 0;
                      g = builtins.elemAt green 1;
                      b = builtins.elemAt green 2;
                    };
                  }
                ];
              }
              {
                conditions = [
                  {
                    condition = "template";
                    value_template = "{{ states('sensor.tv_owner') == 'lily' }}";
                  }
                ];
                sequence = [
                  {
                    action = "script.tv_paint";
                    data = {
                      r = builtins.elemAt lavender 0;
                      g = builtins.elemAt lavender 1;
                      b = builtins.elemAt lavender 2;
                    };
                  }
                ];
              }
            ];
          }
        ];
      };

      # A press either yields the day or is refused.
      #   source = core | kimberly | lily
      tv_press = {
        alias = "TV: handle a button press";
        mode = "queued";
        max = 4;
        fields = {
          source = {description = "core, kimberly, or lily";};
        };
        sequence = [
          {
            variables = {
              owner = "{{ states('sensor.tv_owner') }}";
              allowed = "{{ source == 'core' or source == owner }}";
              other = "{{ 'lily' if owner == 'kimberly' else 'kimberly' }}";
              this_led = "{{
                {'core': 'light.tv_living_room_led',
                 'kimberly': 'light.tv_bed_kimberly_led',
                 'lily': 'light.tv_bed_lily_led'}[source]
              }}";
            };
          }
          {
            "if" = [
              {
                condition = "template";
                value_template = "{{ allowed }}";
              }
            ];
            "then" = [
              # Set the target first, then the date. While the date is still
              # yesterday the override does not apply, so this order cannot
              # produce a transient flip to the previous target.
              {
                action = "input_select.select_option";
                target.entity_id = "input_select.tv_yield_to";
                data.option = "{{ other }}";
              }
              {
                action = "input_datetime.set_datetime";
                target.entity_id = "input_datetime.tv_yield_date";
                data.date = "{{ now().date() }}";
              }
            ];
            "else" = [
              {
                action = "script.tv_denied";
                data.led = "{{ this_led }}";
              }
            ];
          }
        ];
      };

      # Brief red strobe, then restore the correct colour.
      tv_denied = {
        alias = "TV: flash a refused press";
        mode = "restart";
        fields = {
          led = {description = "entity_id of the LED to flash";};
        };
        sequence = [
          {
            action = "light.turn_on";
            target.entity_id = "{{ led }}";
            data = {
              effect = "Denied";
              brightness = 204;
            };
          }
          {delay = "00:00:01.6";}
          {action = "script.tv_push";}
        ];
      };
    };

    automation = [
      {
        alias = "TV: owner changed → repaint";
        id = "tv_owner_changed";
        trigger = [
          {
            platform = "state";
            entity_id = "sensor.tv_owner";
          }
        ];
        action = [{action = "script.tv_push";}];
      }
      {
        alias = "TV: Home Assistant start → repaint";
        id = "tv_start_repaint";
        trigger = [
          {
            platform = "homeassistant";
            event = "start";
          }
        ];
        action = [{action = "script.tv_push";}];
      }
      {
        alias = "TV: device reconnected → repaint";
        id = "tv_device_reconnected";
        trigger = [
          {
            platform = "state";
            entity_id = [
              "light.tv_living_room_led"
              "light.tv_bed_kimberly_led"
              "light.tv_bed_lily_led"
            ];
            from = "unavailable";
          }
        ];
        action = [{action = "script.tv_push";}];
      }
      {
        alias = "TV: living room button → yield";
        id = "tv_press_core";
        trigger = [
          {
            platform = "state";
            entity_id = "binary_sensor.tv_living_room_button";
            to = "on";
          }
        ];
        action = [
          {
            action = "script.tv_press";
            data.source = "core";
          }
        ];
      }
      {
        alias = "TV: Kimberly bedroom button → yield";
        id = "tv_press_kimberly";
        trigger = [
          {
            platform = "state";
            entity_id = "binary_sensor.tv_bed_kimberly_button";
            to = "on";
          }
        ];
        action = [
          {
            action = "script.tv_press";
            data.source = "kimberly";
          }
        ];
      }
      {
        alias = "TV: Lily bedroom button → yield";
        id = "tv_press_lily";
        trigger = [
          {
            platform = "state";
            entity_id = "binary_sensor.tv_bed_lily_button";
            to = "on";
          }
        ];
        action = [
          {
            action = "script.tv_press";
            data.source = "lily";
          }
        ];
      }
    ];
  };
}

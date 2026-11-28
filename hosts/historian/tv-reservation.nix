# TV room rota — weekday ownership with a one-day yield.
#
# Two people share the living room. Ownership is a function of the weekday,
# and the current owner can hand the rest of the day to the other person.
#
#   Rota:  editable in Home Assistant (one dropdown per weekday). The
#          calendar assigns the day at midnight; nothing has to be claimed.
#   Yield: the owner presses their bedroom button OR the living-room
#          button to GIVE UP the day. The room then belongs to nobody and
#          every LED goes dark. That lasts until the next midnight, when
#          the calendar assigns a fresh day. A button can surrender a
#          right; it cannot take one.
#
# STORED STATE IS TINY. The rota and the two colours are user-editable
# helpers so they can be changed from the HA UI with no rebuild. Only the
# yield override carries runtime state, and it expires by itself: the
# override only counts when its stored date is today, so there is no
# midnight automation and no cleanup job.
#
# Config lives in two places on purpose:
#   - knobs (rota days, colours)      -> HA helpers, edited in the UI
#   - structure (device roles, logic) -> this file, versioned in git
#
# Three ESP32 nodes mirror the result on their onboard LED:
#   tv-living-room   LED + button
#   tv-bed-kimberly  LED + button
#   tv-bed-lily      LED + button
#
# Entity ids derive from each node's ESPHome *friendly_name*, not from its
# `esphome.name`. Friendly "TV Bedroom Kimberly" gives the entity prefix
# tv_bedroom_kimberly while the mDNS name is tv-bed-kimberly. Every rule
# below uses the ENTITY prefix; changing a friendly_name renames entities.
#
# The living-room button cannot know who pressed it. It therefore gives up
# whoever currently owns the day, which means either person could release
# the other's day from the living room. That is accepted on trust between
# two people; it is noted here so it is not mistaken for a bug.
{
  lib,
  ...
}: let
  # Default rota, used only as the initial helper values.
  # Lily takes the remaining days: Tuesday, Wednesday, Thursday.
  rota = {
    mon = "kimberly";
    tue = "lily";
    wed = "lily";
    thu = "lily";
    fri = "kimberly";
    sat = "kimberly";
    sun = "kimberly";
  };

  dayNames = {
    mon = "Monday";
    tue = "Tuesday";
    wed = "Wednesday";
    thu = "Thursday";
    fri = "Friday";
    sat = "Saturday";
    sun = "Sunday";
  };

  rotaHelpers =
    lib.mapAttrs' (
      key: value:
      lib.nameValuePair "tv_rota_${key}" {
        name = "Rota: ${dayNames.${key}}";
        options = ["kimberly" "lily"];
        initial = value;
        icon = "mdi:calendar-${key}";
      }
    )
    rota;
in {
  services.home-assistant.config.homeassistant.packages.tv_rota = {
    # ------------------------------------------------------------------
    # Knobs the household owns. Everything here is editable in the HA UI
    # (Settings -> Devices & Services -> Helpers) and takes effect at once.
    # ------------------------------------------------------------------
    input_select =
      rotaHelpers
      // {
        tv_yield_to = {
          name = "TV: Yield To";
          # none   = no override, follow the rota
          # nobody = the rota owner gave up the day; the room is free
          options = ["none" "kimberly" "lily" "nobody"];
          icon = "mdi:swap-horizontal";
        };
      };

    input_text = {
      tv_colour_kimberly = {
        name = "Colour: Kimberly";
        initial = "#28C850";
        min = 7;
        max = 7;
        mode = "text";
        icon = "mdi:palette";
      };
      tv_colour_lily = {
        name = "Colour: Lily";
        initial = "#9670DC";
        min = 7;
        max = 7;
        mode = "text";
        icon = "mdi:palette";
      };
    };

    # Independent brightness per device, in percent. The living room LED
    # and the bedroom LEDs live in different rooms with different light
    # levels, so one shared value would be wrong. 1% is the floor: 0 would
    # make the ownership colour invisible, which is the whole point.
    input_number = {
      tv_brightness_living_room = {
        name = "Brightness: Living Room";
        min = 1;
        max = 100;
        step = 1;
        initial = 60;
        unit_of_measurement = "%";
        mode = "slider";
        icon = "mdi:brightness-6";
      };
      tv_brightness_kimberly = {
        name = "Brightness: Kimberly";
        min = 1;
        max = 100;
        step = 1;
        initial = 60;
        unit_of_measurement = "%";
        mode = "slider";
        icon = "mdi:brightness-6";
      };
      tv_brightness_lily = {
        name = "Brightness: Lily";
        min = 1;
        max = 100;
        step = 1;
        initial = 60;
        unit_of_measurement = "%";
        mode = "slider";
        icon = "mdi:brightness-6";
      };
    };

    input_button.tv_yield_now = {
      name = "Yield the room now";
      icon = "mdi:swap-horizontal";
    };

    input_datetime.tv_yield_date = {
      name = "TV: Yield Date";
      has_date = true;
      has_time = false;
      icon = "mdi:calendar-arrow-right";
    };

    # ------------------------------------------------------------------
    # Derived state. Nothing below is stored.
    # ------------------------------------------------------------------
    template = [
      {
        sensor = [
          {
            name = "TV: Rota Owner";
            unique_id = "tv_rota_owner";
            icon = "mdi:calendar-week";
            state = ''
              {% set m = {
                1: 'input_select.tv_rota_mon',
                2: 'input_select.tv_rota_tue',
                3: 'input_select.tv_rota_wed',
                4: 'input_select.tv_rota_thu',
                5: 'input_select.tv_rota_fri',
                6: 'input_select.tv_rota_sat',
                7: 'input_select.tv_rota_sun',
              } %}
              {{ states(m[now().isoweekday()]) }}
            '';
          }
          {
            name = "TV: Yielded";
            unique_id = "tv_yielded";
            icon = "mdi:swap-horizontal";
            state = ''
              {% set y = states('input_select.tv_yield_to') %}
              {% set d = states('input_datetime.tv_yield_date') %}
              {% set rota = states('sensor.tv_rota_owner') %}
              {{ 'true' if y in ['kimberly', 'lily', 'nobody'] and d == (now().date() | string) and y != rota else 'false' }}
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
          {
            name = "TV: Colour";
            unique_id = "tv_colour";
            icon = "mdi:palette";
            state = ''
              {% set owner = states('sensor.tv_owner') %}
              {% set raw = states('input_text.tv_colour_kimberly') if owner == 'kimberly'
                           else (states('input_text.tv_colour_lily') if owner == 'lily' else '000000') %}
              {% set hx = raw | replace("#", "") | trim | upper %}
              {% set ok = hx | length == 6 and (hx | regex_findall('^[0-9A-F]{6}$') | length) == 1 %}
              {{ hx if ok else ('28C850' if owner == 'kimberly' else ('9670DC' if owner == 'lily' else '000000')) }}
            '';
          }
        ];
      }
    ];

    script = {
      # r/g/b arrive as strings from templates and are coerced back to ints
      # by the light service schema; a templated list is used because Home
      # Assistant does not accept a single templated expression here.
      tv_paint = {
        alias = "TV: paint devices";
        mode = "restart";
        fields = {
          r = {description = "Red 0-255";};
          g = {description = "Green 0-255";};
          b = {description = "Blue 0-255";};
        };
        # One call per device so each keeps its own brightness. The light
        # service schema coerces the templated percent back to 0-255.
        sequence = map (d: {
          action = "light.turn_on";
          target.entity_id = d.entity;
          data = {
            rgb_color = ["{{ r | int }}" "{{ g | int }}" "{{ b | int }}"];
            brightness = "{{ (states('input_number.${d.helper}') | float(60) * 255 / 100) | round(0) | int }}";
            effect = "None";
          };
        }) [
          {
            entity = "light.tv_living_room_led";
            helper = "tv_brightness_living_room";
          }
          {
            entity = "light.tv_bedroom_kimberly_led";
            helper = "tv_brightness_kimberly";
          }
          {
            entity = "light.tv_bedroom_lily_led";
            helper = "tv_brightness_lily";
          }
        ];
      };

      # Resolve the owner's colour, then paint.
      # Free room = all LEDs off. That is the whole point of the null
      # state: "off" says nobody holds the day, which no colour can say.
      tv_push = {
        alias = "TV: paint the owner's colour, or go dark when free";
        mode = "restart";
        sequence = [
          {
            variables = {
              hx = "{{ states('sensor.tv_colour') }}";
              owner = "{{ states('sensor.tv_owner') }}";
            };
          }
          {
            "if" = [
              {
                condition = "template";
                value_template = "{{ owner == 'nobody' }}";
              }
            ];
            "then" = [
              {
                action = "light.turn_off";
                target.entity_id = [
                  "light.tv_living_room_led"
                  "light.tv_bedroom_kimberly_led"
                  "light.tv_bedroom_lily_led"
                ];
              }
            ];
            "else" = [
              {
                action = "script.tv_paint";
                data = {
                  r = "{{ hx[0:2] | int(0, 16) }}";
                  g = "{{ hx[2:4] | int(0, 16) }}";
                  b = "{{ hx[4:6] | int(0, 16) }}";
                };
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
          # `owner` gets its own step on purpose. Nix emits attribute sets
          # in alphabetical order and HA renders variables in order, so any
          # variable that reads `owner` must come after it. Merging these
          # steps once silently denied every press.
          {
            variables = {
              owner = "{{ states('sensor.tv_owner') }}";
            };
          }
          {
            variables = {
              # release = giving up the day (lights go dark)
              # denied  = not yours to touch, or nothing left to give up
              #
              # There is deliberately no "claim": ownership is assigned by
              # the calendar when the day rolls over, and a button can only
              # surrender a right, never take one.
              move = "{% set mine = source != 'core' %}{{ 'release' if ((source == 'core' and owner in ['kimberly', 'lily']) or (mine and owner == source)) else 'denied' }}";
              this_led = "{{
                {'core': 'light.tv_living_room_led',
                 'kimberly': 'light.tv_bedroom_kimberly_led',
                 'lily': 'light.tv_bedroom_lily_led'}[source]
              }}";
            };
          }
          {
            variables = {
              destination = "{{ 'nobody' if move == 'release' else source }}";
            };
          }
          {
            "if" = [
              {
                condition = "template";
                value_template = "{{ move != 'denied' }}";
              }
            ];
            "then" = [
              # Set the target before the date: while the date is still
              # yesterday the override does not apply, so this order cannot
              # flash the previous target.
              {
                action = "input_select.select_option";
                target.entity_id = "input_select.tv_yield_to";
                data.option = "{{ destination }}";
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
        alias = "TV: owner, colour or brightness changed → repaint";
        id = "tv_repaint";
        trigger =
          [
            {
              platform = "state";
              entity_id = "sensor.tv_owner";
            }
            {
              platform = "state";
              entity_id = "sensor.tv_colour";
            }
          ]
          ++ map (helper: {
            platform = "state";
            entity_id = "input_number.${helper}";
          }) [
            "tv_brightness_living_room"
            "tv_brightness_kimberly"
            "tv_brightness_lily"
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
              "light.tv_bedroom_kimberly_led"
              "light.tv_bedroom_lily_led"
            ];
            from = "unavailable";
          }
        ];
        action = [{action = "script.tv_push";}];
      }
      {
        alias = "TV: yield-now helper button";
        id = "tv_yield_now";
        trigger = [
          {
            platform = "state";
            entity_id = "input_button.tv_yield_now";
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
            entity_id = "binary_sensor.tv_bedroom_kimberly_button";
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
            entity_id = "binary_sensor.tv_bedroom_lily_button";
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

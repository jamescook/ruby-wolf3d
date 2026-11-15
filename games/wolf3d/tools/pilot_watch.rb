# frozen_string_literal: true

# A COMBAT LOG TO WATCH WHILE THE BOT PLAYS: follows the run log tools/play_shareware.rb --run-log is
# writing, and prints each event as a line a person reads. Given a folder, it follows the newest log
# in it, and moves to the next one when a newer appears, so it can sit beside a run of many seeds.
#
#   ruby games/wolf3d/tools/pilot_watch.rb                     every run under tmp/pilot, newest first
#   ruby games/wolf3d/tools/pilot_watch.rb games/wolf3d/tmp/pilot/baseline-2026-11-15
#   ruby games/wolf3d/tools/pilot_watch.rb run.jsonl
#
# Shots are left out unless --shots is given: a chain gun fires hundreds.

require "json"

# With nothing given it watches every run the bot writes under the game's tmp/pilot.
path = ARGV.reject { |arg| arg.start_with?("--") }.first || File.expand_path("../tmp/pilot", __dir__)
shots = ARGV.include?("--shots")
SECONDS = 60.0
# Weapons::KNIFE to Weapons::CHAIN_GUN, as the run log writes them.
GUNS = ["knife", "pistol", "machine gun", "chain gun"].freeze

def gun(number) = GUNS.fetch(number.to_i, number.to_s)

# The newest run log in +path+ or any folder under it, so one command follows every run made after it.
def newest(path) = File.directory?(path) ? Dir[File.join(path, "**", "*.jsonl")].max_by { |file| File.mtime(file) } : path

def man(by)
  return "nobody" unless by

  "#{by['kind']} from #{by['home']&.join(',')}, #{by['distance']} away#{by['in_front'] ? '' : ', not in front'}"
end

def line_for(event, shots)
  time = event["frame"] ? format("%6.1fs", event["frame"] / SECONDS) : "       "
  floor = event["floor"] ? "floor #{event['floor']}" : ""
  case event["event"]
  when "run" then "RUN   #{event.reject { |key, _| key == 'event' }.map { |key, value| "#{key} #{value}" }.join(', ')}"
  when "floor_start"
    "#{time} #{floor} STARTS  health #{event['health']}, #{event['ammo']} rounds, #{gun(event['weapon'])}, #{event['lives']} lives"
  when "floor_end" then "#{time} #{floor} DONE    health #{event['health']}, #{event['ammo']} rounds"
  when "wound"
    format("%s %s hit    -%-3d -> %3d health  %-14s at %s, %d in line, by %s", time, floor, event["damage"],
           [event["health"], 0].max, event["tactic"], event["at"]&.join(","), event["men_with_line"], man(event["by"]))
  when "kill" then "#{time} #{floor} kill    #{event['kind']} from #{event['home']&.join(',')}#{", #{event['left']} left" if event['left']}"
  when "stuck"
    "#{time} #{floor} STUCK   2 min unchanged at #{event['at']&.join(',')}, #{event['tactic']}, #{event['health']} health, #{event['ammo']} rounds"
  when "status"
    "#{time} #{floor} ...     #{event['tactic']} at #{event['at']&.join(',')}, #{event['health']} health, #{event['ammo']} rounds"
  when "tactic" then "#{time} #{floor} now     #{event['tactic']} at #{event['at']&.join(',')}, #{event['health']} health"
  when "hold" then "#{time} #{floor} HOLDS   at #{event['at']&.join(',')}, #{event['health']} health: several men could see the next step"
  when "go_on" then "#{time} #{floor} goes on from #{event['at']&.join(',')}, #{event['health']} health"
  when "death" then "#{time} #{floor} DIED    at #{event['at']&.join(',')}, #{event['tactic']}, by #{man(event['by'])}"
  when "end" then "#{time} #{floor} #{event['won'] ? 'WON' : 'LOST'}"
  when "shot"
    "#{time} #{floor} shot    #{gun(event['weapon'])},#{event['hit'] ? 'hit' : 'missed'}, nearest #{event['distance']}" if shots
  end
end

path = File.expand_path(path)
abort "There is no #{path}. Give the folder the seeds write to, or one run log." unless File.exist?(path)
puts "Watching #{path}"
puts "Each seed builds the game first, about a minute with nothing to show." if File.directory?(path)
$stdout.flush

# How long without a new line before it says so, so a quiet stretch never looks like a hang.
QUIET_SECONDS = 15

current = nil
file = nil
heard = Time.now
loop do
  latest = newest(path)
  if latest && latest != current
    file&.close
    current = latest
    file = File.open(current)
    puts "\n=== #{File.basename(File.dirname(current))}/#{File.basename(current)} ==="
    heard = Time.now
  end
  line = file&.gets
  if line&.end_with?("\n")
    text = line_for(JSON.parse(line), shots)
    puts text if text
    heard = Time.now
  else
    file&.seek(-line.bytesize, IO::SEEK_CUR) if line
    if Time.now - heard > QUIET_SECONDS
      puts "  ... nothing new for #{QUIET_SECONDS} s (#{current ? 'the next seed may be building' : 'no run log yet'})"
      heard = Time.now
    end
    sleep 0.5
  end
  $stdout.flush
end

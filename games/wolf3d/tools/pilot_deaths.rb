# frozen_string_literal: true

# EACH OF BJ'S DEATHS, TOLD AS IT HAPPENED, from the run logs that tools/play_shareware.rb --run-log
# writes. Where tools/pilot_hot_spots.rb adds the runs together, this reads one death at a time: the
# life it ended (the floor, which time round, what BJ started that life with), then every wound of
# that life in order, with the health it left, what the pilot was doing, how many men had a line to
# him and who most likely fired. The last wounds are the story of the death.
#
#   ruby tools/pilot_deaths.rb run1.jsonl run2.jsonl ...
#
# A summary closes it: what the pilot was doing at each death, and the health it had when the wounds
# that killed it began (the first wound of the last ten seconds).

require "json"

abort "Give one or more run logs. tools/play_shareware.rb --run-log FILE writes one." if ARGV.empty?

FRAMES_A_SECOND = 60
LAST_SECONDS = 10

def man_name(man)
  return "nobody" unless man

  where = man["home"]&.join(",")
  sight = man["no_line"] ? ", no line by the pilot's reckoning" : ""
  side = man["in_front"] ? "in front" : "not in front"
  "#{man['kind']} from #{where} at #{man['distance']} cells, #{side}#{sight}"
end

deaths = []
ARGV.each do |path|
  events = File.readlines(path).map { |line| JSON.parse(line) }
  seed = events.find { |event| event["event"] == "run" }&.fetch("seed", nil)
  life = nil
  times_round = Hash.new(0)
  events.each do |event|
    case event["event"]
    when "floor_start"
      times_round[event["floor"]] += 1
      life = { start: event, round: times_round[event["floor"]], wounds: [] }
    when "wound"
      life[:wounds] << event if life
    when "death"
      deaths << { path: path, seed: seed, life: life, death: event } if life
    end
  end
end

deaths.each do |found|
  life = found[:life]
  start = life[:start]
  death = found[:death]
  puts format("SEED %s, FLOOR %d, life %d on it, died at frame %d (%d s into the life) at %s, %s",
              found[:seed] || "?", death["floor"], life[:round], death["frame"],
              (death["frame"] - start["frame"]) / FRAMES_A_SECOND, death["at"].join(","), death["tactic"])
  puts format("  started the life with %d health, %d rounds, %s", start["health"], start["ammo"], start["weapon"] || "?")
  life[:wounds].each do |wound|
    recent = death["frame"] - wound["frame"] <= LAST_SECONDS * FRAMES_A_SECOND ? "*" : " "
    puts format("  %s frame %6d  -%-3d to %3d health  %-14s at %-11s %d in line  by %s", recent, wound["frame"],
                wound["damage"], [wound["health"], 0].max, wound["tactic"], wound["at"].join(","),
                wound["men_with_line"], man_name(wound["by"]))
  end
  puts
end

puts "#{deaths.length} deaths"
by_tactic = deaths.group_by { |found| found[:death]["tactic"] }.transform_values(&:length)
puts "doing, at the death: #{by_tactic.sort_by { |_, count| -count }.map { |tactic, count| "#{tactic} #{count}" }.join(', ')}"
going_in = deaths.map do |found|
  recent = found[:life][:wounds].select { |wound| found[:death]["frame"] - wound["frame"] <= LAST_SECONDS * FRAMES_A_SECOND }
  first = recent.first
  first ? first["health"] + first["damage"] : nil
end.compact
puts "health when the last ten seconds' wounds began: #{going_in.sort.join(' ')}"

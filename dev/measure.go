// Build inside the pinned WoWSims module with the with_db tag (see README).
package main

import (
	"bufio"
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"io"
	"os"
	"path/filepath"

	"github.com/wowsims/forever/sim"
	"github.com/wowsims/forever/sim/core"
	"github.com/wowsims/forever/sim/core/proto"
	"google.golang.org/protobuf/encoding/protojson"
)

type Measurement struct {
	Stats      []float64 `json:"stats"`
	Pseudo     []float64 `json:"pseudo"`
	Sets       []string  `json:"sets"`
	DTPS       float64   `json:"dtps"`
	TMI        float64   `json:"tmi"`
	Mean       float64   `json:"mean"`
	SD         float64   `json:"sd"`
	Iterations int32     `json:"iterations"`
}

// Namespace by the simulator binary (including its embedded game database).
func cacheDirectory() string {
	root := os.Getenv("BISFIT_SIM_CACHE")
	if root == "" {
		return ""
	}
	executable, err := os.Executable()
	if err != nil {
		panic(err)
	}
	file, err := os.Open(executable)
	if err != nil {
		panic(err)
	}
	defer file.Close()
	hash := sha256.New()
	if _, err := io.Copy(hash, file); err != nil {
		panic(err)
	}
	dir := filepath.Join(root, fmt.Sprintf("%x", hash.Sum(nil)))
	if err := os.MkdirAll(dir, 0755); err != nil {
		panic(err)
	}
	return dir
}

func saveMeasurement(path string, m Measurement) {
	file, err := os.CreateTemp(filepath.Dir(path), ".pending-*")
	if err != nil {
		panic(err)
	}
	defer os.Remove(file.Name())
	err = json.NewEncoder(file).Encode(m)
	closeErr := file.Close()
	if err != nil {
		panic(err)
	}
	if closeErr != nil {
		panic(closeErr)
	}
	if err := os.Rename(file.Name(), path); err != nil {
		panic(err)
	}
}

// Each helper process appends one line so parallel workers report counts together.
func reportCacheCounts(hits, misses int) {
	path := os.Getenv("BISFIT_SIM_STATS")
	if path == "" {
		return
	}
	file, err := os.OpenFile(path, os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0644)
	if err != nil {
		panic(err)
	}
	defer file.Close()
	if _, err := fmt.Fprintf(file, "%d\t%d\n", hits, misses); err != nil {
		panic(err)
	}
}

func main() {
	dir := cacheDirectory()
	hits, misses := 0, 0
	sim.RegisterAll()
	scanner := bufio.NewScanner(os.Stdin)
	scanner.Buffer(make([]byte, 65536), 4<<20)
	encoder := json.NewEncoder(os.Stdout)
	for scanner.Scan() {
		path := ""
		if dir != "" {
			path = filepath.Join(dir, fmt.Sprintf("%x.json", sha256.Sum256(scanner.Bytes())))
			if cached, err := os.ReadFile(path); err == nil {
				var m Measurement
				if json.Unmarshal(cached, &m) == nil && len(m.Stats) > 0 && len(m.Pseudo) > 0 {
					if err := encoder.Encode(m); err != nil {
						panic(err)
					}
					hits++
					continue
				}
			}
		}
		misses++
		req := &proto.RaidSimRequest{}
		if err := protojson.Unmarshal(scanner.Bytes(), req); err != nil {
			panic(err)
		}
		sheet := core.ComputeStats(&proto.ComputeStatsRequest{Raid: req.Raid, Encounter: req.Encounter, SkipRotation: true})
		p := sheet.RaidStats.Parties[0].Players[0]
		m := Measurement{Stats: p.FinalStats.Stats, Pseudo: p.FinalStats.PseudoStats, Sets: p.Sets}
		if req.SimOptions.Iterations > 0 {
			result := core.RunRaidSim(req)
			if result.Error != nil {
				panic(result.Error.Message)
			}
			metrics := result.RaidMetrics.Parties[0].Players[0]
			if metrics.Dtps != nil {
				m.DTPS = metrics.Dtps.Avg
			}
			if metrics.Tmi != nil {
				m.TMI = metrics.Tmi.Avg
			}
			m.Mean, m.SD, m.Iterations = metrics.Dps.Avg, metrics.Dps.Stdev, result.IterationsDone
			if m.Mean <= 0 || m.Iterations != req.SimOptions.Iterations {
				panic("incomplete damage simulation")
			}
		}
		if path != "" {
			saveMeasurement(path, m)
		}
		if err := encoder.Encode(m); err != nil {
			panic(err)
		}
	}
	if err := scanner.Err(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	reportCacheCounts(hits, misses)
}

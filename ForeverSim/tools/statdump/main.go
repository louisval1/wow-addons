package main

import (
	"fmt"
	"os"

	"github.com/wowsims/forever/sim"
	"github.com/wowsims/forever/sim/core"
	"github.com/wowsims/forever/sim/core/proto"
	"github.com/wowsims/forever/sim/core/stats"
	"google.golang.org/protobuf/encoding/protojson"
)

func main() {
	sim.RegisterAll()
	data, _ := os.ReadFile(os.Args[1])
	rsr := &proto.RaidSimRequest{}
	if err := (protojson.UnmarshalOptions{DiscardUnknown: true}).Unmarshal(data, rsr); err != nil {
		panic(err)
	}
	res := core.ComputeStats(&proto.ComputeStatsRequest{Raid: rsr.Raid, Encounter: rsr.Encounter})
	ps := res.RaidStats.Parties[0].Players[0]
	show := func(name string, u *proto.UnitStats) {
		if u == nil {
			return
		}
		fmt.Println("==", name)
		for i, v := range u.Stats {
			if v != 0 {
				fmt.Printf("  %s %.2f\n", stats.Stat(i).StatName(), v)
			}
		}
		fmt.Println("  pseudo", u.PseudoStats)
	}
	show("base", ps.BaseStats)
	show("gear", ps.GearStats)
	show("talents", ps.TalentsStats)
	show("buffs", ps.BuffsStats)
	show("consumes", ps.ConsumesStats)
	show("final", ps.FinalStats)
}

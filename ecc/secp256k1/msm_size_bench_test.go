// Copyright 2026 Consensys Software Inc.
// Licensed under the Apache License, Version 2.0. See the LICENSE file for details.

package secp256k1

import (
	"fmt"
	"math/big"
	"testing"

	"github.com/consensys/gnark-crypto/ecc"
	"github.com/consensys/gnark-crypto/ecc/secp256k1/fr"
)

// MSM sizes to benchmark: n = 2^k for k = 1..10.
var msmBenchSizes = []int{2, 4, 8, 16, 32, 64, 128, 256, 512, 1024}

// BenchmarkMSMSizes times MultiExp (Pippenger) and a naive
// scalar-mul-and-add loop for n in {2, 4, ..., 1024}, single-threaded.
//
// Run with:
//
//	go test -run='^$' -bench=BenchmarkMSMSizes -benchtime=2s ./ecc/secp256k1
func BenchmarkMSMSizes(b *testing.B) {
	const nbSamples = 1024

	var (
		samplePoints  [nbSamples]G1Affine
		sampleScalars [nbSamples]fr.Element
	)
	fillBenchScalars(sampleScalars[:])
	fillBenchBasesG1(samplePoints[:])

	// MultiExp pinned to a single goroutine for a fair comparison
	// against the (single-threaded) naive loop.
	cfg := ecc.MultiExpConfig{NbTasks: 1}

	for _, n := range msmBenchSizes {
		n := n

		b.Run(fmt.Sprintf("multimult/%d", n), func(b *testing.B) {
			var testPoint G1Affine
			b.ResetTimer()
			for i := 0; i < b.N; i++ {
				testPoint.MultiExp(samplePoints[:n], sampleScalars[:n], cfg)
			}
		})

		b.Run(fmt.Sprintf("naive/%d", n), func(b *testing.B) {
			scalarsBig := make([]*big.Int, n)
			for i := 0; i < n; i++ {
				scalarsBig[i] = new(big.Int)
				sampleScalars[i].BigInt(scalarsBig[i])
			}
			var acc, tmp, pj G1Jac
			b.ResetTimer()
			for k := 0; k < b.N; k++ {
				acc = G1Jac{} // identity (Z = 0)
				for i := 0; i < n; i++ {
					pj.FromAffine(&samplePoints[i])
					tmp.ScalarMultiplication(&pj, scalarsBig[i])
					acc.AddAssign(&tmp)
				}
			}
		})
	}
}

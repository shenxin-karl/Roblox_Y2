return {
  initialUnlockedSlotCount = 4,
  initialStrengthLevel = 1,
  initialCoins = 0,
  slotUnlockCurve = {
    kind = "curve",
    input = {
      rounding = "none",
      min = 1,
      max = 30,
    },
    formula = {
      kind = "BaseExp",
      base = 0,
      multiplier = {
        kind = "constant",
        value = 100,
      },
      power = {
        kind = "linear",
        ranges = {
          {
            fromInput = 1,
            toInput = 4,
            fromValue = 2.7,
            toValue = 2.7,
          },
          {
            fromInput = 5,
            toInput = 5,
            fromValue = 1,
            toValue = 1,
          },
          {
            fromInput = 6,
            toInput = 18,
            fromValue = 2.7,
            toValue = 2.8,
          },
          {
            fromInput = 19,
            toInput = 30,
            fromValue = 2.75,
            toValue = 2.28,
          },
        },
      },
      rounding = "floor",
    },
  },
  miningRefreshInterval = 180,
  miningSpawnCount = 10,
  mutationCurves = {
    input = {
      rounding = "none",
      min = 1,
      max = 8,
    },
    columns = {
      {
        key = "probability",
        formula = {
          weights = {
            6004,
            2401,
            961,
            384,
            154,
            61,
            25,
            10,
          },
        },
      },
      {
        key = "incomeMultiplier",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 1,
                toValue = 1,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 1.5,
                toValue = 1.5,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 2,
                toValue = 2,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 3,
                toValue = 3,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 5,
                toValue = 5,
              },
              {
                fromInput = 6,
                toInput = 6,
                fromValue = 8,
                toValue = 8,
              },
              {
                fromInput = 7,
                toInput = 7,
                fromValue = 15,
                toValue = 15,
              },
              {
                fromInput = 8,
                toInput = 8,
                fromValue = 20,
                toValue = 20,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "none",
        },
      },
    },
  },
  oreCollectInterval = 15,
  smeltingLuckWeightCurve = {
    kind = "curve",
    input = {
      rounding = "none",
      min = 0,
      max = 4,
    },
    formula = {
      kind = "Power",
      base = 0,
      multiplier = {
        kind = "linear",
        ranges = {
          {
            fromInput = 0,
            toInput = 0,
            fromValue = 10,
            toValue = 10,
          },
          {
            fromInput = 1,
            toInput = 1,
            fromValue = 20,
            toValue = 20,
          },
          {
            fromInput = 2,
            toInput = 2,
            fromValue = 40,
            toValue = 40,
          },
          {
            fromInput = 3,
            toInput = 3,
            fromValue = 20,
            toValue = 20,
          },
          {
            fromInput = 4,
            toInput = 4,
            fromValue = 10,
            toValue = 10,
          },
        },
      },
      power = {
        kind = "constant",
        value = 0,
      },
      rounding = "none",
    },
  },
  swordUpgradeCurves = {
    input = {
      rounding = "none",
      min = 1,
    },
    columns = {
      {
        key = "upgradeCost",
        formula = {
          kind = "BaseExp",
          base = 0,
          multiplier = {
            kind = "constant",
            value = 4.5,
          },
          power = {
            kind = "constant",
            value = 1.28,
          },
          rounding = "none",
        },
      },
      {
        key = "levelMultiplier",
        formula = {
          kind = "BaseExp",
          base = -0.11,
          multiplier = {
            kind = "constant",
            value = 1,
          },
          power = {
            kind = "constant",
            value = 1.11,
          },
          rounding = "none",
        },
      },
    },
  },
  baseUpgradePriceCurve = {
    kind = "curve",
    input = {
      rounding = "none",
      min = 1,
      max = 22,
    },
    formula = {
      kind = "Power",
      base = 0,
      multiplier = {
        kind = "constant",
        value = 50000,
      },
      power = {
        kind = "linear",
        ranges = {
          {
            fromInput = 1,
            toInput = 2,
            fromValue = 2,
            toValue = 4,
          },
          {
            fromInput = 3,
            toInput = 4,
            fromValue = 4,
            toValue = 4.3,
          },
          {
            fromInput = 5,
            toInput = 5,
            fromValue = 5.8,
            toValue = 5.8,
          },
        },
      },
      rounding = "round",
    },
  },
  strengthUpgradePriceCurve = {
    kind = "curve",
    input = {
      rounding = "none",
      min = 1,
      max = 22,
    },
    formula = {
      kind = "Reference",
      multiply = 1,
      rounding = "round",
      sourceCurve = {
        kind = "curve",
        input = {
          rounding = "none",
          min = 1,
          max = 22,
        },
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "constant",
            value = 50000,
          },
          power = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 2,
                fromValue = 2,
                toValue = 4,
              },
              {
                fromInput = 3,
                toInput = 4,
                fromValue = 4,
                toValue = 4.3,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 5.8,
                toValue = 5.8,
              },
            },
          },
          rounding = "round",
        },
      },
    },
  },
  forgeUpgradePriceCurve = {
    kind = "curve",
    input = {
      rounding = "none",
      min = 1,
      max = 21,
    },
    formula = {
      kind = "Reference",
      multiply = 1,
      rounding = "round",
      sourceCurve = {
        kind = "curve",
        input = {
          rounding = "none",
          min = 1,
          max = 22,
        },
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "constant",
            value = 50000,
          },
          power = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 2,
                fromValue = 2,
                toValue = 4,
              },
              {
                fromInput = 3,
                toInput = 4,
                fromValue = 4,
                toValue = 4.3,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 5.8,
                toValue = 5.8,
              },
            },
          },
          rounding = "round",
        },
      },
    },
  },
  incomeUpgradePriceCurve = {
    kind = "curve",
    input = {
      rounding = "none",
      min = 1,
      max = 21,
    },
    formula = {
      kind = "Reference",
      multiply = 1,
      rounding = "round",
      sourceCurve = {
        kind = "curve",
        input = {
          rounding = "none",
          min = 1,
          max = 22,
        },
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "constant",
            value = 50000,
          },
          power = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 2,
                fromValue = 2,
                toValue = 4,
              },
              {
                fromInput = 3,
                toInput = 4,
                fromValue = 4,
                toValue = 4.3,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 5.8,
                toValue = 5.8,
              },
            },
          },
          rounding = "round",
        },
      },
    },
  },
  carryUpgradePriceCurve = {
    kind = "curve",
    input = {
      rounding = "none",
      min = 1,
      max = 3,
    },
    formula = {
      kind = "Reference",
      sampleAt = {
        ["1"] = 3,
        ["2"] = 6,
        ["3"] = 9,
      },
      multiply = 3,
      rounding = "round",
      sourceCurve = {
        kind = "curve",
        input = {
          rounding = "none",
          min = 1,
          max = 22,
        },
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "constant",
            value = 50000,
          },
          power = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 2,
                fromValue = 2,
                toValue = 4,
              },
              {
                fromInput = 3,
                toInput = 4,
                fromValue = 4,
                toValue = 4.3,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 5.8,
                toValue = 5.8,
              },
            },
          },
          rounding = "round",
        },
      },
    },
  },
  luckyFirstStrikePercent = 20,
  luckyForgeMinQualityOffset = 0,
  luckyForgeMaxQualityOffset = 2,
  luckyForgeOffsetWeightCurve = {
    kind = "curve",
    input = {
      min = 0,
      max = 2,
    },
    formula = {
      kind = "Power",
      base = 0,
      multiplier = {
        kind = "linear",
        ranges = {
          {
            fromInput = 0,
            toInput = 0,
            fromValue = 20,
            toValue = 20,
          },
          {
            fromInput = 1,
            toInput = 1,
            fromValue = 70,
            toValue = 70,
          },
          {
            fromInput = 2,
            toInput = 2,
            fromValue = 10,
            toValue = 10,
          },
        },
      },
      power = {
        kind = "constant",
        value = 0,
      },
      rounding = "none",
    },
  },
  forgeQualityCurves = {
    input = {
      min = 1,
      max = 22,
    },
    columns = {
      {
        key = "qualityBase",
        formula = {
          kind = "Power",
          base = -2,
          multiplier = {
            kind = "constant",
            value = 2,
          },
          power = {
            kind = "constant",
            value = 1,
          },
          rounding = "none",
        },
      },
      {
        key = "qualityCap",
        input = {
          source = "column",
          key = "qualityBase",
        },
        formula = {
          kind = "Power",
          base = 8,
          multiplier = {
            kind = "constant",
            value = 1,
          },
          power = {
            kind = "constant",
            value = 1,
          },
          rounding = "none",
        },
      },
    },
  },
  forgeHammerCurves = {
    input = {
      min = 0,
      max = 7,
    },
    columns = {
      {
        key = "unchanged",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 0,
                toInput = 0,
                fromValue = 5,
                toValue = 5,
              },
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 5,
                toValue = 5,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 12,
                toValue = 12,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 15,
                toValue = 15,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 18,
                toValue = 18,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 25,
                toValue = 25,
              },
              {
                fromInput = 6,
                toInput = 6,
                fromValue = 10,
                toValue = 10,
              },
              {
                fromInput = 7,
                toInput = 7,
                fromValue = 15,
                toValue = 15,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "none",
        },
      },
      {
        key = "destroy",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 0,
                toInput = 0,
                fromValue = 1,
                toValue = 1,
              },
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 1.5,
                toValue = 1.5,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 2,
                toValue = 2,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 3,
                toValue = 3,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 4,
                toValue = 4,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 5,
                toValue = 5,
              },
              {
                fromInput = 6,
                toInput = 6,
                fromValue = 7,
                toValue = 7,
              },
              {
                fromInput = 7,
                toInput = 7,
                fromValue = 10,
                toValue = 10,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "none",
        },
      },
    },
  },
  forgeMinBroken = 4,
  forgeExpectedGain = 3,
  forgeMaxSuccess = 90,
  forgeBlankBonus = 5,
  forgeBonusCap = 10,
  forgeDecay = 50,
  forgeOverMin = 1,
  forgeRateCurve = {
    kind = "curve",
    input = {
      min = -3,
      max = 2,
    },
    formula = {
      kind = "Power",
      base = 0,
      multiplier = {
        kind = "linear",
        ranges = {
          {
            fromInput = -3,
            toInput = -3,
            fromValue = 99.5,
            toValue = 99.5,
          },
          {
            fromInput = -2,
            toInput = -2,
            fromValue = 95,
            toValue = 95,
          },
          {
            fromInput = -1,
            toInput = -1,
            fromValue = 80,
            toValue = 80,
          },
          {
            fromInput = 0,
            toInput = 0,
            fromValue = 35,
            toValue = 35,
          },
          {
            fromInput = 1,
            toInput = 1,
            fromValue = 20,
            toValue = 20,
          },
          {
            fromInput = 2,
            toInput = 2,
            fromValue = 10,
            toValue = 10,
          },
        },
      },
      power = {
        kind = "constant",
        value = 0,
      },
      rounding = "none",
    },
  },
  forgeMultiCurves = {
    input = {
      min = 1,
      max = 5,
    },
    columns = {
      {
        key = "gain2",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 20,
                toValue = 20,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 30,
                toValue = 30,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 25,
                toValue = 25,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 25,
                toValue = 25,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "none",
        },
      },
      {
        key = "gain4",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 10,
                toValue = 10,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 12,
                toValue = 12,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "none",
        },
      },
      {
        key = "gain6",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 5,
                toValue = 5,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 7,
                toValue = 7,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "none",
        },
      },
      {
        key = "gain8",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 4,
                toValue = 4,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "none",
        },
      },
      {
        key = "gain10",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 2,
                toValue = 2,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "none",
        },
      },
    },
  },
  forgeMinSuccess = 10,
  incomeUpgradeCurves = {
    input = {
      rounding = "none",
      min = 1,
      max = 22,
    },
    columns = {
      {
        key = "effect",
        formula = {
          kind = "Power",
          base = 0.5,
          multiplier = {
            kind = "constant",
            value = 0.5,
          },
          power = {
            kind = "constant",
            value = 1,
          },
          rounding = "none",
        },
      },
    },
  },
  swordSizeIncomeStepPercent = 400,
  swordQualityIncomeCurve = {
    kind = "curve",
    input = {
      rounding = "none",
      min = 1,
      max = 52,
    },
    formula = {
      kind = "BaseExp",
      base = 0,
      multiplier = {
        kind = "constant",
        value = 20,
      },
      power = {
        kind = "constant",
        value = 1.28,
      },
      rounding = "round",
    },
  },
  initialDiamonds = 35,
  initialPaidMultiplierTier = 0,
  offlineIncomeRate = 0.1,
  offlineMaxSeconds = 10800,
  dailyDiamondReward = 18,
  paidMultiplierCurves = {
    input = {
      rounding = "none",
      min = 0,
      max = 11,
    },
    columns = {
      {
        key = "multiplier",
        formula = {
          kind = "BaseExp",
          base = 0,
          multiplier = {
            kind = "constant",
            value = 1,
          },
          power = {
            kind = "constant",
            value = 2,
          },
          rounding = "none",
        },
      },
      {
        key = "diamondCost",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 0,
                toInput = 0,
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 35,
                toValue = 35,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 48,
                toValue = 48,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 60,
                toValue = 60,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 98,
                toValue = 98,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 288,
                toValue = 288,
              },
              {
                fromInput = 6,
                toInput = 6,
                fromValue = 588,
                toValue = 588,
              },
              {
                fromInput = 7,
                toInput = 7,
                fromValue = 1188,
                toValue = 1188,
              },
              {
                fromInput = 8,
                toInput = 8,
                fromValue = 2688,
                toValue = 2688,
              },
              {
                fromInput = 9,
                toInput = 9,
                fromValue = 5688,
                toValue = 5688,
              },
              {
                fromInput = 10,
                toInput = 10,
                fromValue = 12888,
                toValue = 12888,
              },
              {
                fromInput = 11,
                toInput = 11,
                fromValue = 28888,
                toValue = 28888,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "none",
        },
      },
    },
  },
  strengthUpgradeCurves = {
    input = {
      rounding = "none",
      min = 0,
      max = 330,
    },
    columns = {
      {
        key = "cartSpeed",
        formula = {
          kind = "Power",
          base = 40,
          multiplier = {
            kind = "constant",
            value = 3,
          },
          power = {
            kind = "constant",
            value = 1,
          },
          rounding = "none",
        },
      },
    },
  },
  cartReturnSpeedMultiplier = 2,
  mineGateCurves = {
    input = {
      rounding = "none",
      min = 1,
      max = 22,
    },
    columns = {
      {
        key = "requiredStrength",
        formula = {
          kind = "Power",
          base = -15,
          multiplier = {
            kind = "constant",
            value = 15,
          },
          power = {
            kind = "constant",
            value = 1,
          },
          rounding = "round",
        },
      },
      {
        key = "oreHealth",
        input = {
          source = "column",
          key = "requiredStrength",
        },
        formula = {
          kind = "Power",
          base = 3,
          multiplier = {
            kind = "constant",
            value = 3,
          },
          power = {
            kind = "constant",
            value = 1,
          },
          rounding = "round",
        },
      },
      {
        key = "stationDistance",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 160,
                toValue = 160,
              },
              {
                fromInput = 2,
                toInput = 6,
                fromValue = 480,
                toValue = 1760,
              },
              {
                fromInput = 7,
                toInput = 18,
                fromValue = 2160,
                toValue = 6560,
              },
              {
                fromInput = 19,
                toInput = 22,
                fromValue = 7040,
                toValue = 8480,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "none",
        },
      },
    },
  },
  mineHitSeconds = 0.8,
  mineRefillSeconds = 6,
}

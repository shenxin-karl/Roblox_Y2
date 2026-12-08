return {
  initialUnlockedSlotCount = 5,
  initialCoins = 0,
  slotUnlockCurve = {
    kind = "curve",
    input = {
      rounding = "none",
      min = 1,
      max = 30,
    },
    formula = {
      kind = "Power",
      base = 0,
      multiplier = {
        kind = "constant",
        value = 210,
      },
      power = {
        kind = "constant",
        value = 3,
      },
      rounding = "floor",
    },
  },
  miningRefreshInterval = 300,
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
  smeltingUpgradeCurves = {
    input = {
      rounding = "none",
      min = 1,
      max = 32,
    },
    columns = {
      {
        key = "upgradeCost",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "constant",
            value = 1000,
          },
          power = {
            kind = "constant",
            value = 2,
          },
          rounding = "floor",
        },
      },
    },
  },
  upgradePriceCurves = {
    input = {
      rounding = "none",
      min = 1,
      max = 11,
    },
    columns = {
      {
        key = "basePrice",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 247380,
                toValue = 247380,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 14630000,
                toValue = 14630000,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 208620000,
                toValue = 208620000,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 2443400000,
                toValue = 2443400000,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 18506000000,
                toValue = 18506000000,
              },
              {
                fromInput = 6,
                toInput = 6,
                fromValue = 112100000000,
                toValue = 112100000000,
              },
              {
                fromInput = 7,
                toInput = 7,
                fromValue = 516800000000,
                toValue = 516800000000,
              },
              {
                fromInput = 8,
                toInput = 8,
                fromValue = 1862000000000,
                toValue = 1862000000000,
              },
              {
                fromInput = 9,
                toInput = 9,
                fromValue = 7524000000000,
                toValue = 7524000000000,
              },
              {
                fromInput = 10,
                toInput = 10,
                fromValue = 29298000000000,
                toValue = 29298000000000,
              },
              {
                fromInput = 11,
                toInput = 11,
                fromValue = 36329520000000,
                toValue = 36329520000000,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "round",
        },
      },
      {
        key = "forgingPrice",
        input = {
          source = "column",
          key = "basePrice",
        },
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "constant",
            value = 2,
          },
          power = {
            kind = "constant",
            value = 1,
          },
          rounding = "round",
        },
      },
      {
        key = "speedPrice",
        input = {
          source = "column",
          key = "basePrice",
        },
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "constant",
            value = 1.5,
          },
          power = {
            kind = "constant",
            value = 1,
          },
          rounding = "round",
        },
      },
    },
  },
  carryUpgradePricing = {
    input = {
      rounding = "none",
      min = 1,
      max = 3,
    },
    columns = {
      {
        key = "baseLevel",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 3,
                toValue = 3,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 6,
                toValue = 6,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 9,
                toValue = 9,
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
        key = "priceMultiplier",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 3,
                toValue = 3,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 3,
                toValue = 3,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 3,
                toValue = 3,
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
  forgeQualityCurves = {
    input = {
      min = 1,
      max = 12,
    },
    columns = {
      {
        key = "expectedMin",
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
                toInput = 12,
                fromValue = 4,
                toValue = 44,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "round",
        },
      },
      {
        key = "expectedMax",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 8,
                toValue = 8,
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
                fromValue = 18,
                toValue = 18,
              },
              {
                fromInput = 4,
                toInput = 12,
                fromValue = 20,
                toValue = 52,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "round",
        },
      },
      {
        key = "qualityCap",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 8,
                toValue = 8,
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
                fromValue = 18,
                toValue = 18,
              },
              {
                fromInput = 4,
                toInput = 12,
                fromValue = 20,
                toValue = 52,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "round",
        },
      },
    },
  },
  forgeHammerCurves = {
    input = {
      min = 1,
      max = 51,
    },
    columns = {
      {
        key = "success",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 95,
                toValue = 95,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 85,
                toValue = 85,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 80,
                toValue = 80,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 75,
                toValue = 75,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 65,
                toValue = 65,
              },
              {
                fromInput = 6,
                toInput = 6,
                fromValue = 55,
                toValue = 55,
              },
              {
                fromInput = 7,
                toInput = 7,
                fromValue = 30,
                toValue = 30,
              },
              {
                fromInput = 8,
                toInput = 51,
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
        key = "unchanged",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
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
              {
                fromInput = 8,
                toInput = 51,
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
      {
        key = "destroy",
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
                fromValue = 0,
                toValue = 0,
              },
              {
                fromInput = 6,
                toInput = 6,
                fromValue = 3,
                toValue = 3,
              },
              {
                fromInput = 7,
                toInput = 7,
                fromValue = 7,
                toValue = 7,
              },
              {
                fromInput = 8,
                toInput = 51,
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
  forgeLowBlankPenalty = 5,
  forgeHighBlankBonus = 5,
  forgeLuckyChance = 80,
  forgeLuckyJumps = {
    weights = {
      3948,
      2764,
      1934,
      1354,
    },
  },
  forgeLuckyJumpSizeCurve = {
    kind = "curve",
    input = {
      min = 1,
      max = 4,
    },
    formula = {
      kind = "Power",
      base = 0,
      multiplier = {
        kind = "linear",
        ranges = {
          {
            fromInput = 1,
            toInput = 3,
            fromValue = 2,
            toValue = 4,
          },
          {
            fromInput = 4,
            toInput = 4,
            fromValue = 6,
            toValue = 6,
          },
        },
      },
      power = {
        kind = "constant",
        value = 0,
      },
      rounding = "round",
    },
  },
  speedUpgradeCurves = {
    input = {
      rounding = "none",
      min = 1,
      max = 12,
    },
    columns = {
      {
        key = "effect",
        formula = {
          kind = "Power",
          base = 10.8,
          multiplier = {
            kind = "constant",
            value = 1.2,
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
  incomeUpgradeCurves = {
    input = {
      rounding = "none",
      min = 1,
      max = 12,
    },
    columns = {
      {
        key = "effect",
        formula = {
          kind = "Power",
          base = 0.75,
          multiplier = {
            kind = "constant",
            value = 0.25,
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
      min = 1,
      max = 345,
    },
    columns = {
      {
        key = "upgradeCost",
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 2,
                toInput = 31,
                fromValue = 42,
                toValue = 650,
              },
              {
                fromInput = 32,
                toInput = 61,
                fromValue = 650,
                toValue = 160417,
              },
              {
                fromInput = 62,
                toInput = 91,
                fromValue = 160417,
                toValue = 2287500,
              },
              {
                fromInput = 92,
                toInput = 121,
                fromValue = 2287500,
                toValue = 26791667,
              },
              {
                fromInput = 122,
                toInput = 151,
                fromValue = 26791667,
                toValue = 202916667,
              },
              {
                fromInput = 152,
                toInput = 181,
                fromValue = 202916667,
                toValue = 1229166667,
              },
              {
                fromInput = 182,
                toInput = 211,
                fromValue = 1229166667,
                toValue = 5666666667,
              },
              {
                fromInput = 212,
                toInput = 241,
                fromValue = 5666666667,
                toValue = 20416666667,
              },
              {
                fromInput = 242,
                toInput = 271,
                fromValue = 20416666667,
                toValue = 82500000000,
              },
              {
                fromInput = 272,
                toInput = 301,
                fromValue = 82500000000,
                toValue = 321250000000,
              },
              {
                fromInput = 302,
                toInput = 316,
                fromValue = 321250000000,
                toValue = 580000000000,
              },
              {
                fromInput = 317,
                toInput = 345,
                fromValue = 598482142857,
                toValue = 1115982142857,
              },
            },
          },
          power = {
            kind = "constant",
            value = 0,
          },
          rounding = "round",
        },
      },
    },
  },
  mineGateCurves = {
    input = {
      rounding = "none",
      min = 1,
      max = 24,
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
    },
  },
  mineHitSeconds = 0.8,
  mineRefillSeconds = 6,
}

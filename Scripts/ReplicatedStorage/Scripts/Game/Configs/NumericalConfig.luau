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
  baseUpgradePriceCurve = {
    kind = "curve",
    input = {
      rounding = "none",
      min = 1,
      max = 11,
    },
    formula = {
      kind = "Power",
      base = 0,
      multiplier = {
        kind = "linear",
        ranges = {
          {
            fromInput = 1,
            toInput = 1,
            fromValue = 1250,
            toValue = 1250,
          },
          {
            fromInput = 2,
            toInput = 2,
            fromValue = 259159,
            toValue = 259159,
          },
          {
            fromInput = 3,
            toInput = 3,
            fromValue = 5413023,
            toValue = 5413023,
          },
          {
            fromInput = 4,
            toInput = 4,
            fromValue = 68357832,
            toValue = 68357832,
          },
          {
            fromInput = 5,
            toInput = 5,
            fromValue = 627510780,
            toValue = 627510780,
          },
          {
            fromInput = 6,
            toInput = 6,
            fromValue = 4289504314,
            toValue = 4289504314,
          },
          {
            fromInput = 7,
            toInput = 7,
            fromValue = 23276508628,
            toValue = 23276508628,
          },
          {
            fromInput = 8,
            toInput = 8,
            fromValue = 98961206902,
            toValue = 98961206902,
          },
          {
            fromInput = 9,
            toInput = 9,
            fromValue = 373139367820,
            toValue = 373139367820,
          },
          {
            fromInput = 10,
            toInput = 10,
            fromValue = 1483642241380,
            toValue = 1483642241380,
          },
          {
            fromInput = 11,
            toInput = 11,
            fromValue = 5165721982759,
            toValue = 5165721982759,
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
  strengthUpgradePriceCurve = {
    kind = "curve",
    input = {
      rounding = "none",
      min = 1,
      max = 11,
    },
    formula = {
      kind = "Reference",
      multiply = 2,
      rounding = "round",
      sourceCurve = {
        kind = "curve",
        input = {
          rounding = "none",
          min = 1,
          max = 11,
        },
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 1250,
                toValue = 1250,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 259159,
                toValue = 259159,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 5413023,
                toValue = 5413023,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 68357832,
                toValue = 68357832,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 627510780,
                toValue = 627510780,
              },
              {
                fromInput = 6,
                toInput = 6,
                fromValue = 4289504314,
                toValue = 4289504314,
              },
              {
                fromInput = 7,
                toInput = 7,
                fromValue = 23276508628,
                toValue = 23276508628,
              },
              {
                fromInput = 8,
                toInput = 8,
                fromValue = 98961206902,
                toValue = 98961206902,
              },
              {
                fromInput = 9,
                toInput = 9,
                fromValue = 373139367820,
                toValue = 373139367820,
              },
              {
                fromInput = 10,
                toInput = 10,
                fromValue = 1483642241380,
                toValue = 1483642241380,
              },
              {
                fromInput = 11,
                toInput = 11,
                fromValue = 5165721982759,
                toValue = 5165721982759,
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
  strengthUpgradeWeightCurve = {
    kind = "curve",
    input = {
      rounding = "none",
      min = 0,
      max = 14,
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
            fromValue = 0.1,
            toValue = 0.1,
          },
          {
            fromInput = 1,
            toInput = 1,
            fromValue = 0.2,
            toValue = 0.2,
          },
          {
            fromInput = 2,
            toInput = 2,
            fromValue = 0.49,
            toValue = 0.49,
          },
          {
            fromInput = 3,
            toInput = 3,
            fromValue = 0.97,
            toValue = 0.97,
          },
          {
            fromInput = 4,
            toInput = 4,
            fromValue = 1.65,
            toValue = 1.65,
          },
          {
            fromInput = 5,
            toInput = 5,
            fromValue = 2.53,
            toValue = 2.53,
          },
          {
            fromInput = 6,
            toInput = 6,
            fromValue = 3.59,
            toValue = 3.59,
          },
          {
            fromInput = 7,
            toInput = 7,
            fromValue = 4.86,
            toValue = 4.86,
          },
          {
            fromInput = 8,
            toInput = 8,
            fromValue = 6.31,
            toValue = 6.31,
          },
          {
            fromInput = 9,
            toInput = 9,
            fromValue = 7.96,
            toValue = 7.96,
          },
          {
            fromInput = 10,
            toInput = 10,
            fromValue = 9.8,
            toValue = 9.8,
          },
          {
            fromInput = 11,
            toInput = 11,
            fromValue = 11.84,
            toValue = 11.84,
          },
          {
            fromInput = 12,
            toInput = 12,
            fromValue = 14.07,
            toValue = 14.07,
          },
          {
            fromInput = 13,
            toInput = 13,
            fromValue = 16.5,
            toValue = 16.5,
          },
          {
            fromInput = 14,
            toInput = 14,
            fromValue = 19.13,
            toValue = 19.13,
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
  forgeUpgradePriceCurve = {
    kind = "curve",
    input = {
      rounding = "none",
      min = 1,
      max = 11,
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
          max = 11,
        },
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 1250,
                toValue = 1250,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 259159,
                toValue = 259159,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 5413023,
                toValue = 5413023,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 68357832,
                toValue = 68357832,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 627510780,
                toValue = 627510780,
              },
              {
                fromInput = 6,
                toInput = 6,
                fromValue = 4289504314,
                toValue = 4289504314,
              },
              {
                fromInput = 7,
                toInput = 7,
                fromValue = 23276508628,
                toValue = 23276508628,
              },
              {
                fromInput = 8,
                toInput = 8,
                fromValue = 98961206902,
                toValue = 98961206902,
              },
              {
                fromInput = 9,
                toInput = 9,
                fromValue = 373139367820,
                toValue = 373139367820,
              },
              {
                fromInput = 10,
                toInput = 10,
                fromValue = 1483642241380,
                toValue = 1483642241380,
              },
              {
                fromInput = 11,
                toInput = 11,
                fromValue = 5165721982759,
                toValue = 5165721982759,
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
  incomeUpgradePriceCurve = {
    kind = "curve",
    input = {
      rounding = "none",
      min = 1,
      max = 11,
    },
    formula = {
      kind = "Reference",
      multiply = 5,
      rounding = "round",
      sourceCurve = {
        kind = "curve",
        input = {
          rounding = "none",
          min = 1,
          max = 11,
        },
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 1250,
                toValue = 1250,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 259159,
                toValue = 259159,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 5413023,
                toValue = 5413023,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 68357832,
                toValue = 68357832,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 627510780,
                toValue = 627510780,
              },
              {
                fromInput = 6,
                toInput = 6,
                fromValue = 4289504314,
                toValue = 4289504314,
              },
              {
                fromInput = 7,
                toInput = 7,
                fromValue = 23276508628,
                toValue = 23276508628,
              },
              {
                fromInput = 8,
                toInput = 8,
                fromValue = 98961206902,
                toValue = 98961206902,
              },
              {
                fromInput = 9,
                toInput = 9,
                fromValue = 373139367820,
                toValue = 373139367820,
              },
              {
                fromInput = 10,
                toInput = 10,
                fromValue = 1483642241380,
                toValue = 1483642241380,
              },
              {
                fromInput = 11,
                toInput = 11,
                fromValue = 5165721982759,
                toValue = 5165721982759,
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
          max = 11,
        },
        formula = {
          kind = "Power",
          base = 0,
          multiplier = {
            kind = "linear",
            ranges = {
              {
                fromInput = 1,
                toInput = 1,
                fromValue = 1250,
                toValue = 1250,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 259159,
                toValue = 259159,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 5413023,
                toValue = 5413023,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 68357832,
                toValue = 68357832,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 627510780,
                toValue = 627510780,
              },
              {
                fromInput = 6,
                toInput = 6,
                fromValue = 4289504314,
                toValue = 4289504314,
              },
              {
                fromInput = 7,
                toInput = 7,
                fromValue = 23276508628,
                toValue = 23276508628,
              },
              {
                fromInput = 8,
                toInput = 8,
                fromValue = 98961206902,
                toValue = 98961206902,
              },
              {
                fromInput = 9,
                toInput = 9,
                fromValue = 373139367820,
                toValue = 373139367820,
              },
              {
                fromInput = 10,
                toInput = 10,
                fromValue = 1483642241380,
                toValue = 1483642241380,
              },
              {
                fromInput = 11,
                toInput = 11,
                fromValue = 5165721982759,
                toValue = 5165721982759,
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
  luckyFirstStrikePercent = 20,
  luckyForgeMinQualityOffset = 2,
  luckyForgeMaxQualityOffset = 4,
  forgeQualityCurves = {
    input = {
      min = 1,
      max = 12,
    },
    columns = {
      {
        key = "qualityBase",
        formula = {
          kind = "Power",
          base = -4,
          multiplier = {
            kind = "constant",
            value = 4,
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
      min = 1,
      max = 7,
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
                fromValue = 92,
                toValue = 92,
              },
              {
                fromInput = 2,
                toInput = 2,
                fromValue = 79,
                toValue = 79,
              },
              {
                fromInput = 3,
                toInput = 3,
                fromValue = 74,
                toValue = 74,
              },
              {
                fromInput = 4,
                toInput = 4,
                fromValue = 60,
                toValue = 60,
              },
              {
                fromInput = 5,
                toInput = 5,
                fromValue = 47,
                toValue = 47,
              },
              {
                fromInput = 6,
                toInput = 6,
                fromValue = 36,
                toValue = 36,
              },
              {
                fromInput = 7,
                toInput = 7,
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
  forgeBlankAdjustmentCurve = {
    kind = "curve",
    input = {
      min = -22,
      max = 23,
    },
    formula = {
      kind = "Power",
      base = 0,
      multiplier = {
        kind = "linear",
        ranges = {
          {
            fromInput = -22,
            toInput = 2,
            fromValue = 110,
            toValue = -10,
          },
          {
            fromInput = 3,
            toInput = 3,
            fromValue = -20,
            toValue = -20,
          },
          {
            fromInput = 4,
            toInput = 23,
            fromValue = -35,
            toValue = -320,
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
  forgeMinSuccess = 10,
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
      max = 315,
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

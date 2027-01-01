-- Foothold's cargo. It uses MOOSE CTLD, with prices and ranks added.
do
  local report = Tools.report

  function CommsUI.cargo.foothold()
    local function onSide(my)
      if type(my) ~= "table" then return end
      local extra = { dcsStatics = true }
      -- Foothold offers zone supplies and warehouse supplies in its Logistics menu instead of CTLD's own menu
      local kinds = { ["Zone supplies"] = true, Warehouse = my == Foothold_ctld or type(GlobalSettings) == "table" and GlobalSettings.pvpEnabled == true }
      function extra.show(cargo, type)
        if type ~= "Object" or WarehouseLogistics ~= true or not kinds[cargo.Subcategory or ""] then return false end
        return not my._readCargoPolicy or (my:_readCargoPolicy(cargo:GetName())) ~= false
      end
      if CTLDCost == true and type(bc) == "table" and type(bc.accounts) == "table" then
        function extra.cost(cargo)
          local key = cargo:GetName()
          local price = my.GetCargoPrice and my:GetCargoPrice(key, cargo) or not my.GetCargoPrice and priceOf and priceOf(key)
          local rank = my.GetCargoReqRank and my:GetCargoReqRank(key, cargo) or not my.GetCargoReqRank and reqRankOf and reqRankOf(key)
          return tonumber(price) or 0, tonumber(rank) or 0
        end
        function extra.may(player, price, rank)
          if price <= 0 then return true end
          if rank > 0 and RankingSystem and type(bc.getPlayerRank) == "function" then
            local mine = tonumber((bc:getPlayerRank(player.name))) or 0
            if mine < rank then return false, "Needs rank " .. rank .. ". You are rank " .. mine .. "." end
          end
          local have = tonumber(bc.accounts[my.coalition]) or 0
          if have < price then return false, "Costs " .. price .. " credits. Your side has " .. math.floor(have) .. "." end
          return true
        end
      end
      if CTLDCost == true and type(bc) == "table" and type(bc.accounts) == "table" then
        function extra.status() return "Credits: " .. math.floor(tonumber(bc.accounts[my.coalition]) or 0) end
      end
      CommsUI.cargo.moose(my, "Foothold", extra)
    end
    -- Foothold loads its CTLD a moment after its other scripts, so wait for it
    local function connect()
      if type(Foothold_ctld) ~= "table" then return false end
      onSide(Foothold_ctld)
      onSide(Foothold_redCtld)
      return true
    end
    if connect() then return end
    local tries = 0
    timer.scheduleFunction(function(_, now)
      if connect() then return nil end
      tries = tries + 1
      if tries < 60 then return now + 1 end
      report("PROBLEM: Foothold's CTLD was not found, so the Cargo window is not available")
    end, nil, timer.getTime() + 1)
  end
end

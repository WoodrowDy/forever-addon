local _,ns=...
local frame,role,classIndex,settings,redraw
local selectors,rows={},{}
local db,defaultTarget,rankSource
local width,height=1110,810
local statFields={{0,"힘"},{1,"민첩"},{2,"체력"},{3,"지능"},{4,"치유력"},{5,"주문 피해"},{17,"적중 평점"}}
local function text(parent,x,y,s)
    local f=parent:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    f:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y);f:SetText(s or "")
    return f
end
local function button(parent,x,y,w,s,click)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetSize(w,24);b:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
    b:SetText(s);b:SetScript("OnClick",click);return b
end
local function tip(b,message)
    b:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetText(message(),1,1,1,1,true);GameTooltip:Show()
    end)
    b:SetScript("OnLeave",function() GameTooltip:Hide() end)
end
local preview,picker
local activeRank
local function sideQuery(side)
    local pin=settings.pins[side] or {}
    return {target=settings.target or defaultTarget, rank=activeRank, pin=pin.id, pinSlot=pin.slot,
            noRep=settings.noRep,noTier=settings.noTier,prefer=false}
end
local displayed={}
local function customKey(side,p)
    return table.concat({side,p.noRep and 1 or 0,p.noTier and 1 or 0,p.pinSlot or 0,p.pin or 0},"/")
end
local function openPicker(slot,side,custom)
    local options={slot=slot,side=side,ids={}}
    ns.plan(ns.classes[classIndex],role,sideQuery(side),options)
    local ids={}
    for id in pairs(options.ids) do ids[#ids+1]=id end
    local c=ns.classes[classIndex]
    local p=sideQuery(side)
    local key=customKey(side,p)
    settings.custom=settings.custom or {}
    local gear=displayed[side]
    local deltas,spellDeltas,direct={},{},{}
    if gear then
        local legal=ns.customOptions(c,role,p,side==1,gear,slot)
        for _,id in ipairs(legal) do direct[id]=true end
        if custom then ids=legal end
        local baseEP=ns.gearEP(role,gear,p.target)
        -- Enhancement can still benefit from spell hit after meeting the melee goal.
        local spellGoal=role=="enhancement" and
            ns.roles.elemental[2]-(activeRank or ns.referenceRank(role))*c.talent.step
        local spellBase=spellGoal and ns.gearEP(role,gear,spellGoal)
        for _,id in ipairs(ids) do
            if direct[id] then
                local updated=ns.replacementGear(c,gear,slot,id)
                local ep=ns.gearEP(role,updated,p.target)
                if ep and baseEP then
                    deltas[id]=math.floor((ep-baseEP)*10000+0.5)/10000
                end
                if spellBase then
                    local spellEP=ns.gearEP(role,updated,spellGoal)
                    if spellEP then spellDeltas[id]=spellEP-spellBase end
                end
            end
        end
    end
    local function orderScore(id) return deltas[id] or ns.itemEP[role][id] end
    table.sort(ids,function(a,b)
        if direct[a]~=direct[b] then return direct[a]==true end
        local x,y=orderScore(a),orderScore(b)
        if x==y then return a<b end
        return x>y
    end)
    local ranks={}
    local previousEP,rank
    for index,id in ipairs(ids) do
        local ep=orderScore(id)
        if ep~=previousEP then rank=index end
        ranks[id]=rank
        previousEP=ep
    end
    if not picker then
        picker=CreateFrame("Frame",nil,frame)
        picker:SetSize(720,422);picker:SetPoint("CENTER");picker:EnableMouse(true)
        picker:SetFrameLevel(frame:GetFrameLevel()+10)
        local bg=picker:CreateTexture(nil,"BACKGROUND");bg:SetAllPoints();bg:SetColorTexture(.05,.06,.08,1)
        picker.title=text(picker,12,10)
        button(picker,664,4,46,"닫기",function() picker:Hide() end)
        picker.summary=text(picker,12,342)
        picker.toggle=button(picker,110,310,188,"",function() openPicker(picker.slot,picker.side,not picker.custom) end)
        picker.prevSlot=button(picker,12,390,82,"이전 부위",function() openPicker((picker.slot+15)%17+1,picker.side,true) end)
        picker.nextSlot=button(picker,315,390,82,"다음 부위",function() openPicker(picker.slot%17+1,picker.side,true) end)
        picker.reset=button(picker,128,390,150,"추천 세트로 초기화",function()
            settings.custom[picker.key]=nil
            redraw()
            openPicker(picker.slot,picker.side,true)
        end)
        picker.entries={}
        for i=1,10 do
            local b=button(picker,12,36+(i-1)*27,696,"",function(self)
                if picker.custom then
                    settings.custom[picker.key]=ns.replacementGear(ns.classes[classIndex],picker.gear,picker.slot,self.id)
                    preview=nil
                    redraw()
                    openPicker(picker.slot,picker.side,true)
                    return
                end
                preview={slot=picker.slot,side=picker.side,id=self.id}
                picker:Hide();redraw()
            end)
            b:SetScript("OnEnter",function(self)
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetHyperlink("item:"..self.id)
                GameTooltip:AddLine(ns.data.items[self.id][2],1,.8,.5,true)
                GameTooltip:AddLine(string.format("아이템 기본 EP %.2f",ns.itemEP[role][self.id]),.6,1,.8)
                if picker.spellDeltas[self.id] then
                    GameTooltip:AddLine(string.format("주문 적중 목표 기준 교체 ΔEP %+.2f",picker.spellDeltas[self.id]),.6,1,.8,true)
                end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave",function() GameTooltip:Hide() end)
            picker.entries[i]=b
        end
        function picker:render()
            local pages=math.max(1,math.ceil(#self.ids/10))
            self.page=math.max(1,math.min(self.page,pages))
            self.title:SetText((self.slot==17 and "성물" or ns.slotNames[self.slot])..
                (self.gear and " · 현재 장비 기준 교체 ΔEP 순위 · " or " · 아이템 기본 EP 순위 · ")..#self.ids.."개 · "..self.page.."/"..pages)
            for i,b in ipairs(self.entries) do
                b.id=self.ids[(self.page-1)*10+i]
                if b.id then
                    local rating=self.deltas[b.id] and string.format("ΔEP %+.2f",self.deltas[b.id]) or string.format("기본 EP %.2f",ns.itemEP[role][b.id])
                    local label=string.format("%d위  |  %s  |  %s",self.ranks[b.id],rating,ns.slotItemName(self.slot,b.id))
                    if self.gear and self.direct[b.id] then
                        local updated=ns.replacementGear(ns.classes[classIndex],self.gear,self.slot,b.id)
                        local hit=ns.gearHitRating(updated)
                        local after=ns.customScore(role,updated,activeRank)
                        local delta=self.baseScore and after and string.format("%+.2f",after-self.baseScore) or "미측정"
                        label=label..string.format("  |  교체 후 적중 %.1f%%  |  Δ%s %s",hit/10,self.unit,delta)
                    elseif self.gear then
                        label=ns.slotItemName(self.slot,b.id).."  |  다른 부위도 바꿔야 착용 가능"
                    end
                    b:SetText(label)
                    b:Show()
                else b:Hide() end
            end
        end
        button(picker,12,310,75,"이전",function() picker.page=picker.page-1;picker:render() end)
        button(picker,323,310,75,"다음",function() picker.page=picker.page+1;picker:render() end)
    end
    picker.custom=custom and gear~=nil
    picker.key,picker.gear=key,gear
    picker.toggle:SetText(picker.custom and "측정 후보로 돌아가기" or "커스텀 · 전체 EP 순위")
    if gear then picker.toggle:Enable() else picker.toggle:Disable() end
    local epHint=role=="enhancement" and "고술 목록은 근접 적중 목표 기준 · 주문 목표 기준 ΔEP는 아이템에 마우스를 올려 확인" or ""
    picker.summary:SetText(epHint)
    for _,b in ipairs({picker.prevSlot,picker.nextSlot,picker.reset}) do
        if picker.custom then b:Show() else b:Hide() end
    end
    if picker.custom then
        local hit=ns.gearHitRating(gear)
        local score=ns.customScore(role,gear,activeRank)
        local unit=role=="bear" and "TMI" or (role=="restoration" or role=="druidHeal") and "HPS" or "DPS"
        picker.summary:SetText(string.format("커스텀 · %s · 장비 적중 %.1f%% · %s\n현재 부위 · %s",
            side==1 and c.material.."만" or "혼합",hit/10,score and string.format("%.1f %s",score,unit) or unit.." 미측정",
            gear[slot]>0 and ns.slotItemName(slot,gear[slot]) or "비어 있음")..(epHint~="" and "\n"..epHint or ""))
    end
    picker.baseScore=gear and ns.customScore(role,gear,activeRank)
    picker.unit=role=="bear" and "TMI" or (role=="restoration" or role=="druidHeal") and "HPS" or "DPS"
    picker.ranks,picker.deltas,picker.spellDeltas,picker.direct=ranks,deltas,spellDeltas,direct
    picker.slot,picker.side,picker.ids,picker.page=slot,side,ids,1
    picker:render();picker:Show()
end
local function numberBox(x)
    local box=CreateFrame("EditBox",nil,frame,"InputBoxTemplate")
    box:SetSize(44,22);box:SetPoint("TOPLEFT",frame,"TOPLEFT",x,-78)
    box:SetAutoFocus(false);box:SetMaxLetters(5);return box
end
local function profile()
    local p=db.profiles[role] or {}
    db.profiles[role]=p
    if not p.pins then
        p.pins={}
        if p.pin then
            for side=1,2 do p.pins[side]={id=p.pin,slot=p.pinSlot} end
        end
        p.pin,p.pinSlot=nil,nil
    end
    return p
end
local function selectRole(key)
    preview=nil
    role=key
    db.lastRole[classIndex]=key
    settings=profile()
    if classIndex==1 and settings.noRep==nil then
        settings.noRep=db.noRep==true;settings.noTier=db.noTier==true
    end
    local class=ns.classes[classIndex]
    local selectable=ns.referenceRank(role)~=nil
    local rank=selectable and ns.currentTalentRank(class)
    activeRank=settings.rank or rank
    rankSource=settings.rank and "수동" or (rank and "내 특성 자동" or "특성 조회 불가 · 직접 입력")
    if not selectable then
        activeRank=nil
        rankSource=role=="bear" and "자연의 테두리 2점 고정" or ""
    end
    local cap=ns.roles[role][2]
    defaultTarget=role=="bear" and 0 or (cap and cap-(activeRank or ns.referenceRank(role) or 0)*class.talent.step)
    frame.bonus:SetText(activeRank and tostring(activeRank) or "")
    frame.target:SetText(tostring(settings.target or defaultTarget or 0))
    redraw()
end
local function selectClass(index)
    classIndex=index
    local c=ns.classes[index]
    for i,b in ipairs(selectors) do
        local key=c.roles[i]
        if key then b.key=key;b:SetText(ns.roles[key][1]);b:Show() else b:Hide() end
    end
    selectRole(db.lastRole[index] or c.roles[1])
end
local function submit(useBonus)
    local limit=ns.roles[role][2]
    if not limit then return end
    local box=useBonus and frame.bonus or frame.target
    local n=tonumber(box:GetText())
    if not n or n<0 or n>(useBonus and ns.classes[classIndex].talent.max or 100) then
        local range=useBonus and (ns.classes[classIndex].talent.max.."점") or "100%"
        frame.notice:SetText("입력 범위 0–"..range);return
    end
    if useBonus and n~=math.floor(n) then frame.notice:SetText("특성 포인트는 정수로 입력하세요.");return end
    if useBonus then
        settings.rank=n;settings.target=nil
    else
        settings.target=n
    end
    box:ClearFocus();selectRole(role)
end
local function build()
    frame=CreateFrame("Frame","BiSFitPlanner",UIParent)
    frame:SetSize(width,height);frame:SetPoint("CENTER");frame:SetFrameStrata("DIALOG")
    frame:EnableMouse(true);frame:SetMovable(true);frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart",frame.StartMoving);frame:SetScript("OnDragStop",frame.StopMovingOrSizing)
    local bg=frame:CreateTexture(nil,"BACKGROUND");bg:SetAllPoints();bg:SetColorTexture(.045,.055,.075,.98)
    table.insert(UISpecialFrames,"BiSFitPlanner")
    text(frame,16,16,"BiSFit")
    for i,c in ipairs(ns.classes) do button(frame,148+(i-1)*104,8,100,c.name,function() selectClass(i) end) end
    local details=button(frame,958,8,94,"계산 기준 ⓘ",function() end)
    tip(details,function() return frame.criteria end)
    button(frame,1060,8,38,"×",function() frame:Hide() end)
    for i=1,4 do selectors[i]=button(frame,16+(i-1)*109,42,105,"",function(self) selectRole(self.key) end) end
    for side=1,2 do
        button(frame,475+(side-1)*113,42,110,side==1 and "왼쪽 고정 해제" or "오른쪽 고정 해제",function()
            settings.pins[side]=nil;preview=nil;redraw()
        end)
    end
    frame.goalLabel=text(frame,16,84)
    frame.target=numberBox(156);frame.apply=button(frame,205,77,62,"조회",function() submit(false) end)
    frame.bonusLabel=text(frame,282,84,"적중 특성 (포인트)")
    frame.bonus=numberBox(408);frame.useBonus=button(frame,458,77,125,"특성 수동 적용",function() submit(true) end)
    frame.mine=button(frame,593,77,92,"내 특성 복귀",function()
        local rank=ns.currentTalentRank(ns.classes[classIndex])
        if rank==nil then frame.notice:SetText("현재 캐릭터 특성 확인 불가 · 포인트를 직접 입력하세요.");return end
        settings.rank=nil;settings.target=nil;selectRole(role)
    end)
    frame.rep=button(frame,700,42,90,"",function() preview=nil;settings.noRep=not settings.noRep;redraw() end)
    frame.tier=button(frame,795,42,90,"",function() preview=nil;settings.noTier=not settings.noTier;redraw() end)
    frame.target:SetScript("OnEnterPressed",function() submit(false) end)
    frame.bonus:SetScript("OnEnterPressed",function() submit(true) end)
    frame.notice=text(frame,16,114)
    local function pending(box, userInput)
        if not userInput then return end
        local target=settings.target or defaultTarget
        frame.notice:SetText(string.format("현재 장비 목표 %s%% · 새 입력 대기 · %s 또는 Enter로 적용",
            tostring(target or 0),box==frame.bonus and "특성 수동 적용" or "조회"))
    end
    for _,box in ipairs({frame.target,frame.bonus}) do
        box:SetScript("OnTextChanged",pending)
        box:SetScript("OnEscapePressed",function(self) self:ClearFocus();selectRole(role) end)
    end
    frame.head={text(frame,86,142),text(frame,382,142)}
    frame.restore=button(frame,0,0,142,"미리보기 · 추천으로 복귀",function()
        preview=nil
        redraw()
    end)
    frame.materialNote=text(frame,86,178)
    frame.status={text(frame,86,160),text(frame,382,160)}
    for slot=1,17 do
        rows[slot]={};local y=202+(slot-1)*34
        text(frame,14,y+9,slot==17 and "성물" or ns.slotNames[slot])
        for side=1,2 do
            local b=CreateFrame("Button",nil,frame)
            b:SetSize(288,33)
            b:SetPoint("TOPLEFT",frame,"TOPLEFT",82+(side-1)*296,-y)
            b:SetScript("OnClick",function(self,key)
                if key~="RightButton" then openPicker(slot,side);return end
                if not self.item or self.item==0 then return end
                preview=nil
                local pin=settings.pins[side]
                if pin and pin.id==self.item and (not pin.slot or pin.slot==slot) then
                    settings.pins[side]=nil
                else settings.pins[side]={id=self.item,slot=slot} end
                redraw()
            end)
            b:RegisterForClicks("LeftButtonUp","RightButtonUp")
            local bg=b:CreateTexture(nil,"BACKGROUND")
            bg:SetAllPoints()
            local shade=slot%2==0 and .085 or .065
            bg:SetColorTexture(shade,shade+.012,shade+.025,1)
            b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight","ADD")
            b.icon=b:CreateTexture(nil,"ARTWORK");b.icon:SetSize(29,29);b.icon:SetPoint("LEFT",3,0)
            b.title=text(b,38,2)
            b.source=text(b,38,17)
            for _,line in ipairs({b.title,b.source}) do
                line:SetWidth(245);line:SetJustifyH("LEFT");line:SetWordWrap(false)
            end
            b.source:SetTextColor(.69,.73,.78)
            b:SetScript("OnEnter",function(self)
                if not self.item or self.item==0 then return end
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetHyperlink("item:"..self.item)
                GameTooltip:AddLine(ns.data.items[self.item][2],1,.8,.5,true)
                GameTooltip:AddLine(string.format("아이템 기본 EP %.2f",ns.itemEP[role][self.item]),.6,1,.8)
                if self.delta~=nil then
                    GameTooltip:AddLine(string.format("반대 열의 이 부위만 교체  %+.2f %s",self.delta,self.unit),1,.84,.5)
                elseif self.unmeasured then GameTooltip:AddLine("이 단일 교체 조합은 미측정",.8,.8,.8) end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave",function() GameTooltip:Hide() end)
            rows[slot][side]=b
        end
    end
    frame.footer=text(frame,16,784)
    frame.summary=text(frame,685,142)
    frame.summary:SetWidth(405);frame.summary:SetJustifyH("LEFT")
    text(frame,685,198,"장비 기본 능력치")
    frame.statHeaders={text(frame,836,198),text(frame,929,198,"혼합"),text(frame,1026,198,"차이")}
    frame.statRows={}
    for index,field in ipairs(statFields) do
        local y=224+(index-1)*22
        text(frame,685,y,field[2])
        frame.statRows[index]={text(frame,836,y),text(frame,929,y),text(frame,1026,y)}
    end
    text(frame,685,401,"계산 기준")
    frame.conditions=text(frame,685,425)
    frame.conditions:SetWidth(402);frame.conditions:SetJustifyH("LEFT")
    frame.conditions:SetSpacing(2)
end
redraw=function()
    local c=ns.classes[classIndex]
    local limit=ns.roles[role][2]
    for _,widget in ipairs({frame.target,frame.apply,frame.goalLabel}) do
        if limit then widget:Show() else widget:Hide() end
    end
    for _,widget in ipairs({frame.bonusLabel,frame.bonus,frame.useBonus,frame.mine}) do
        if ns.referenceRank(role)~=nil then widget:Show() else widget:Hide() end
    end
    frame.goalLabel:SetText("장비 "..(ns.roles[role][3] or "").." 적중 (%)")
    local mode=c.material.."만"
    if classIndex==1 then
        frame.rep:SetText(settings.noRep and "평판 제외" or "평판 포함")
        frame.tier:SetText(settings.noTier and "T0.5 제외" or "T0.5 포함")
        frame.rep:Show();frame.tier:Show()
    else frame.rep:Hide();frame.tier:Hide() end
    frame.bonusLabel:SetText("적중 특성 ("..c.talent.max.."점 만점)")
    for _,b in ipairs(selectors) do if b.key==role then b:Disable() else b:Enable() end end
    local query=sideQuery(1)
    if picker then picker:Hide() end
    if preview then
        frame.restore:ClearAllPoints()
        frame.restore:SetPoint("TOPRIGHT",frame,"TOPLEFT",945,-8)
        frame.restore:Show()
    else
        frame.restore:Hide()
    end
    local left,unused,leftCount=ns.plan(c,role,query,nil,preview)
    local _,right,_,rightCount=ns.plan(c,role,sideQuery(2),nil,preview)
    local function visibleSet(side,recommended)
        local key=customKey(side,sideQuery(side))
        local gear=settings.custom and settings.custom[key]
        if not gear or (preview and preview.side==side) then return recommended end
        -- A new item database can retire a previously saved custom item.
        for _,id in ipairs(gear) do
            if id~=0 and (not ns.data.items[id] or not ns.itemEP[role][id]) then return recommended end
        end
        local score,row=ns.customScore(role,gear,activeRank)
        local hit=ns.gearHitRating(gear)/10
        return {row=row or {gear=gear},score=score,hit=hit,other=0,
            short=math.max(0,(query.target or 0)-hit),custom=true}
    end
    left,right=visibleSet(1,left),visibleSet(2,right)
    local pureMax=limit and ns.maxGearHit(role,query,true)
    local shortage=pureMax and (query.target or 0)-pureMax
    frame.materialNote:SetText(left and shortage and shortage>0 and
        string.format("%s만으론 %.1f%%p 부족 · 안돼 돌아가~",c.material,shortage) or "")
    local changed = {}
    local unit=role=="bear" and "TMI ↓" or (role=="restoration" or role=="druidHeal") and "지속 HPS" or "DPS"
    local ref=ns.referenceRank(role)
    local source=rankSource..(activeRank and (" "..activeRank.."점") or "")
    if ref and activeRank==nil then source=source.." · 참조 "..ref.."점 미리보기" end
    frame.notice:SetText(c.name.." · "..ns.roles[role][1]..(limit and
        (" · "..source.." · 장비 목표 "..tostring(query.target).."%"..(settings.target and " (직접 설정)" or "")) or ""))

    for side=1,2 do
        local pin=settings.pins[side]
        local r=left
        if side==2 then r=right end
        displayed[side]=r and r.row.gear
        local rankLabel=r and r.custom and "커스텀" or preview and preview.side==side and "미리보기" or "측정 세트 1위"
        frame.head[side]:SetText((side==1 and mode or "혼합 허용")..(pin and " ◆" or "")..(r and (" · "..rankLabel.." · "..(r.score and string.format("%.1f %s",r.score,unit) or unit.." 미측정")) or ""))
        frame.status[side]:SetText(limit and (ns.planStatus(r,side==1 and c or nil)..(r and string.format(" · %.1f / %.1f%%",r.hit,query.target)..(r.hit>query.target and string.format(" · %.1f%%p 초과",r.hit-query.target) or "") or "")) or (r and "치유 기준" or "조건에 맞는 후보 없음"))
        if not r and ref and activeRank and activeRank~=ref then
            frame.status[side]:SetText("선택 특성·고정 조건의 측정 후보 없음")
        end
        if r and r.healing then
            frame.status[side]:SetText(string.format("5초당 마나 회복 %.1f · 종료 마나 %.0f",r.healing.mp5,r.healing.ending))
        elseif r and r.dtps then
            frame.status[side]:SetText(string.format("%s · 받는 DPS %.1f",ns.planStatus(r,side==1 and c or nil),r.dtps))
        end
        for slot,line in ipairs(rows) do
            local b=line[side];local id=r and r.row.gear[slot];b.item=id
            local opposite=left
            if side==1 then opposite=right end
            local differs = r and opposite and id ~= opposite.row.gear[slot]
            if side==1 and differs then changed[#changed+1]=slot==17 and "성물" or ns.slotNames[slot] end
            b.delta=opposite and opposite.score and ns.swapDelta(role,opposite.row,slot,id,activeRank,c)
            b.unmeasured=opposite and id and b.delta==nil
            b.unit=unit
            if id and id>0 then
                b.title:SetText((differs and "↔ " or "")..(pin and pin.id==id and (not pin.slot or pin.slot==slot) and "◆ " or "")..ns.slotItemName(slot,id))
                local info=ns.data.items[id]
                local color=ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[info[4]]
                b.title:SetTextColor(color and color.r or 1,color and color.g or 1,color and color.b or 1)
                b.source:SetText(info[2] or "")
                local icon=C_Item.GetItemIconByID(id)
                if not icon and info[5] and info[5]~="" then icon="Interface\\Icons\\"..info[5] end
                b.icon:SetTexture(icon or 134400);b.icon:Show()
            else b.title:SetText("—");b.source:SetText("");b.icon:Hide() end
        end
    end
    local delta=""
    local confirmation=""
    if left and right then
        if left.short>0 or right.short>0 then
            delta=" · 적중 목표 미달 · 동조건 성능 비교 보류"
        elseif not left.score or not right.score then
            delta=" · 커스텀 조합 성능 미측정"
        elseif #changed==0 then
            delta=" · 양쪽 장비 동일"
        else
            local diff=left.score-right.score
            delta=string.format(" · 혼합 대비 %+.2f %s (%+.2f%%) · 교체 %d부위",diff,unit,100*diff/right.score,#changed)
            if unit=="DPS" and (activeRank==nil or activeRank==ref) then
                local lm,rm=left.row.bench or left.row,right.row.bench or right.row
                local confirmed=ns.confirmedDPS or {}
                local l=confirmed[role.."/"..table.concat(left.row.gear,",")]
                local r=confirmed[role.."/"..table.concat(right.row.gear,",")]
                if l and r then
                    local difference=l[1]-r[1]
                    local margin=1.96*math.sqrt(l[2]^2+r[2]^2)
                    confirmation=string.format("\n독립 재측정 각 6,400회 · 차이 %+.2f ± %.2f DPS (약 95%%)",difference,margin)
                    if math.abs(difference)<=margin then delta=delta.." · 우열 불분명" end
                elseif math.abs(diff)<=2*((lm.se or 0)+(rm.se or 0)) then
                    delta=delta.." · 근소한 차이"
                end
            end
        end
    end
    frame.statHeaders[1]:SetText(mode)
    for index,field in ipairs(statFields) do
        local totals={}
        for side,result in ipairs({left or false,right or false}) do
            if result then
                local sum=0
                for _,id in ipairs(result.row.gear) do
                    sum=sum+((ns.gearStats[id] or {})[field[1]] or 0)
                end
                totals[side]=sum
            end
            frame.statRows[index][side]:SetText(result and string.format("%.0f",totals[side]) or "—")
        end
        frame.statRows[index][3]:SetText(left and right and string.format("%+.0f",totals[1]-totals[2]) or "—")
    end
    local criteria
    if unit=="DPS" then
        criteria="63레벨 단일 우두머리 · 평균 5분(4~6분) × "..ns.data.iterations.."회 평균 DPS"
    elseif role=="bear" then
        criteria="자연의 테두리 2점 고정 · 63레벨 우두머리\n180초 × "..ns.druidIterations.bear.."회 · 6초 TMI 낮은 순, 동점이면 받는 DPS"
    else
        local spell=role=="druidHeal" and "무특성 치유의 손길 10단계" or "복원 특성 하급 치유의 물결 6단계"
        criteria=spell.." · 180초 단일 주문 지속 HPS\n고정 MP5 · 초과치유·지속치유 제외"
    end
    local builds=ns.data.rankBuilds and ns.data.rankBuilds[role]
    local build=builds and builds[(activeRank or ref)+1]
    if build then
        criteria=criteria.."\n측정 특성  "..build
    elseif ns.data.builds[role] and ns.data.builds[role]~="" then
        criteria=criteria.."\n기준 특성  "..ns.data.builds[role]
    end
    for i,r in ipairs({left or false,right or false}) do
        if r and r.row.bonuses and #r.row.bonuses>0 then
            criteria=criteria.."\n"..(i==1 and mode or "혼합").." 세트 효과  "..table.concat(r.row.bonuses,", ")
        end
    end
    if unit=="DPS" then
        for side=1,2 do
            local strict=side==1
            local maxHit=ns.maxGearHit(role,sideQuery(side),strict)
            if maxHit then
                local label=side==1 and mode or "혼합"
                criteria=criteria..string.format("\n%s 등록 장비 최대 적중 %.1f%%",label,maxHit)
                local result=right
                if side==1 then result=left end
                if not preview and result and not result.custom and maxHit>=(query.target or 0) and (not result or result.short>0) then
                    frame.status[side]:SetText("목표 달성 가능 · 충족한 측정 후보 없음")
                end
            end
        end
    end
    for side,r in ipairs({left or false,right or false}) do
        if r then
            local m=r.row.bench or r.row
            local sample=activeRank and m.ranks and m.ranks[activeRank+1]
            local se=sample and sample[2] or m.se
            if se and se>0 then
                criteria=criteria..string.format("\n%s DPS 표준오차 %.2f",side==1 and mode or "혼합",se)
            end
        end
    end
    if unit=="DPS" and not preview and left and not left.custom and left.other==0 and left.short==0 then
        local step,slot=ns.oneArmorUpgrade(c,role,query,left)
        if step then
            criteria=criteria..string.format("\n한 부위만 교체 · %s · %s · %+.2f DPS",
                ns.slotNames[slot],ns.itemName(step.item),step.score-left.score)
        else
            criteria=criteria.."\n한 부위만 교체 · 적중을 유지하며 DPS가 오르는 측정 후보 없음"
        end
    end
    if #changed>0 then criteria=criteria.."\n교체 부위 · "..table.concat(changed,", ") end
    local profile
    if ns.data.measurementProfile=="self-buffs-v2" then
        profile="장비 + 자체 버프"..(unit=="DPS" and " · 51점 검증 빌드" or "")
    elseif ns.data.measurementProfile=="self-buffs-v1" then
        profile="이전 측정 조건 · 장비 + 자체 버프 · 적중별 51점 미검증"
    else
        profile="이전 측정 조건 · 적중별 51점 미검증"
    end
    frame.criteria=profile.."\n"..criteria..confirmation.."\n등록 후보 내 비교 · 데이터 "..ns.data.date
    frame.conditions:SetText(frame.criteria)
    frame.summary:SetText((delta:gsub("^ · ","")))
    frame.footer:SetText(string.format("현재 조건의 측정 후보 · %s %d조합 / 혼합 %d조합 · 좌클릭 교체 · 우클릭 해당 열 고정/해제",mode,leftCount,rightCount))
end
SLASH_BISFITPLAN1="/bis"
SLASH_BISFITPLAN2="/bisfit"
SLASH_BISFITPLAN3="/sfit"
SlashCmdList.BISFITPLAN=function()
    if frame and frame:IsShown() then frame:Hide();return end
    BiSFitCharacter=BiSFitCharacter or {}
    db=BiSFitCharacter
    if not db.profiles then
        db.profiles={}
        if db.spec and db.pin then db.profiles[db.spec]={pin=db.pin} end
    end
    db.lastRole=db.lastRole or {}
    if not frame then build() end
    frame:SetScale(math.min(1,UIParent:GetWidth()*.98/width,UIParent:GetHeight()*.96/height))
    frame:Show()
    selectClass(classIndex or (UnitClass and select(2,UnitClass("player"))=="DRUID" and 2 or 1))
end

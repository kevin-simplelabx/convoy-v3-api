# Map zones of all of Singapore (URA Master Plan 2019, data.gov.sg), 5 regions + 55 planning areas + 332 subzones;
# replaces ura_subzones. Subzone codes are the same URA codes as before, so stop codes already given never change.
MapZone.sync! if MapZone.count < 390

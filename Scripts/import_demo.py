"""Run python3 Scripts/import_demo.py ../Data-kebun-sutrisno on macOS to rebuild the offline example."""
import json
import math
from pathlib import Path
import re
import shutil
import subprocess
import sys

source = Path(sys.argv[1])
output = Path(__file__).resolve().parents[1] / 'PalmOilFarmer/Features/AssessmentResults/Data/Demo'
vari = json.loads((source / 'vari_result.json').read_text())
request = json.loads((source / 'jadwal_pemupukan_request.json').read_text())
schedule = json.loads((source / 'jadwal_pemupukan_hasil.json').read_text())
photo = source / 'orthomosaic.jpeg'
metadata = vari['metadata']
width, height = metadata['image_width_px'], metadata['image_height_px']
layers = {
    'DemoTreeQuartiles.jpeg': source / Path(metadata['field_tree_vari_quartile_overlay']).name,
    'DemoZoneBoundaries.jpeg': source / Path(metadata['plain_zone_overlay_with_separator']).name,
}
for image in [photo, *layers.values()]:
    dimensions = subprocess.check_output(['sips', '-g', 'pixelWidth', '-g', 'pixelHeight', image], text=True)
    if dict(re.findall(r'pixel(Width|Height): (\d+)', dimensions)) != {'Width': str(width), 'Height': str(height)}:
        raise ValueError(f'{image.name} dimensions disagree with VARI')


def corners(box):
    x1, y1, x2, y2 = (box[key] for key in ('x1', 'y1', 'x2', 'y2'))
    if not (0 <= x1 < x2 <= width and 0 <= y1 < y2 <= height):
        raise ValueError(f'Invalid pixel coordinates {box}')
    return [dict(x=x, y=y) for x, y in ((x1, y1), (x2, y1), (x2, y2), (x1, y2))]


def npk(ratio):
    values = [int(ratio[k]) for k in ('N', 'P2O5', 'K2O', 'MgO')]
    if not values[-1]:
        values.pop()
    return 'NPK-' + '-'.join(map(str, values))


# Match CloudKitReviewDispatchBuilder's pixel space, IDs and engine quartiles.
zones, trees = [], []
for zone in sorted(vari['zones'], key=lambda z: z['zone_id']):
    zone_id = zone['zone_id']
    if len(zone['trees']) != zone['tree_count']:
        raise ValueError(f'Incorrect tree count for zone {zone_id}')
    zones.append(dict(id=zone_id, treeCount=zone['tree_count'], boundingBox=corners(zone['bbox'])))
    for tree in sorted(zone['trees'], key=lambda t: t['tree_id']):
        trees.append(dict(id=tree['tree_id'], zone_id=zone_id, bounding_box=corners(tree['bbox']),
                          healthyness_label=tree['vari_quartile']))

for records, key in [(trees, 'detected_tree_count'), (zones, 'zone_count')]:
    if not records or len({r['id'] for r in records}) != len(records) or len(records) != metadata[key]:
        raise ValueError(f'Invalid {key}')

calc = vari['combined_fertilizer_calculations']
baseline = calc['field_wide_npk_baseline_comparison']
history = baseline['user_blend']
age = baseline['age_based_npk_product_target']
budget = calc['annual_npk_budget_matching']
profile = dict(areaHa=history['farm_area_ha_used'], plantingYear=int(age['age_reference_date'][:4])-age['tree_age_years'],
               blend=npk(history['label_percent']).replace('NPK-', 'NPK '), bagKg=history['bag_size_kg'],
               dose=history['dose_per_tree_kg_per_application'], frequency=request['fertilizerFreq'],
               scheduleCenter=dict(latitude=request['latitude'], longitude=request['longitude']))

# Both sides of the iOS nutrient comparison have units of kg/ha/year.
nutrients = []
for symbol, name in [('N', 'Nitrogen'), ('P', 'Fospor'), ('K', 'Kalium'), ('Mg', 'Magnesium')]:
    data = baseline['nutrient_comparison'][symbol]
    nutrients.append(dict(nutrient_type=name, current=data['recorded_fertilizer_supply_elemental_kg_ha_year'],
                          recommendation=data['baseline_elemental_kg_ha_year']))

# Cost predictions are whole bags. VARI application quantities are separate from purchase weight.
costs, annual_npk, zone_kg = {}, {}, {}
for item in baseline['closest_to_budget_ranking']['ranked_options']:
    key = npk(item['composition_label_percent_n_p2o5_k2o_mgo'])
    costs[key] = dict(total_bags_needed=item['age_adjusted_full_bags_farm_year'], total_kg=item['total_kg'],
                      total_cost=item['npk_full_bag_cost_farm_year_rp'])
    exact = item['age_adjusted_exact_bags_farm_year'] * history['bag_size_kg']
    annual_npk[key] = math.floor(exact * 2 + 0.5) / 2
for row in budget['selected_zone_mg_urea_cost_breakdown']:
    key = row['product_name']
    count = row['full_bags_to_buy']
    costs[key] = dict(total_bags_needed=count, total_kg=count * row['bag_size_kg'], total_cost=row['full_bag_purchase_cost_rp'])
    amounts = {item['zone_id']: item['base_plus_supplement_product_kg_per_zone_per_year']
               for item in vari['fertilizer_product_mass_conversions'] if item['product'] == row['product_key']}
    if set(amounts) != {z['id'] for z in zones} or not math.isclose(sum(amounts.values()), row['field_total_product_kg_year']):
        raise ValueError(f'Invalid zone totals for {key}')
    zone_kg[key] = amounts

# Preserve the operator's explicit dates and per-round doses, including its open-ended wait.
inputs = {item['id']: item for item in request['fertilizers']}
totals = dict.fromkeys(inputs, 0.0)
rounds = []
for period in schedule['rounds']:
    steps = []
    for step in period['steps']:
        product = inputs[step['fertilizer_id']]
        key = product['name']
        if key == 'NPK':
            ratio = product['composition']
            key = npk(dict(N=ratio['N'], P2O5=ratio['P'], K2O=ratio['K'], MgO=ratio['Mg']))
        if (step['name'] != product['name'] or step['bag_kg'] != product['bagKg']
                or step['annual_dose_kg'] != product['overallDoseWeightInKg']):
            raise ValueError(f'Schedule differs from request for {key}')
        totals[product['id']] += step['dose_kg']
        if key not in costs:
            raise ValueError(f'No cost prediction for {key}')
        wait = step['wait_after_days']
        steps.append(dict(product=key, kg=step['dose_kg'], order=step['step'],
                          wait=dict(minimum=wait['min'], maximum=wait['max']) if wait else None))
    rounds.append(dict(order=period['round'], start=period['start_date'], end=period['end_date'], steps=steps))

if not rounds or not (len(rounds) == schedule['rounds_per_year'] == request['fertilizerFreq']):
    raise ValueError('Invalid number of rounds')
for identifier, total in totals.items():
    if not math.isclose(total, inputs[identifier]['overallDoseWeightInKg']):
        raise ValueError(f'Incorrect scheduled total for {identifier}')

# Whitelist only fields displayed by the farmer app. Machine paths and request identifiers stay out.
report = dict(profile=profile, width=width, height=height, zones=zones, trees=trees, nutrients=nutrients,
              costs=costs, budget=round(budget['budget_target_rp']), annualNPK=annual_npk, zoneKg=zone_kg, rounds=rounds)
output.mkdir(parents=True, exist_ok=True)
# Match the iOS renderer's resolution limit while keeping the source pixel grid for hit testing.
for name, image in layers.items():
    subprocess.run(['sips', '-Z', '4096', '-s', 'formatOptions', '90', image, '--out', output / name],
                   check=True, stdout=subprocess.DEVNULL)
(output / 'DemoAssessment.json').write_text(json.dumps(report, separators=(',', ':'), allow_nan=False) + '\n')
shutil.copyfile(photo, output / 'DemoOrthomosaic.jpeg')
print(f'{len(trees)} trees, {len(zones)} zones, {len(rounds)} rounds, {len(annual_npk)} NPK options')

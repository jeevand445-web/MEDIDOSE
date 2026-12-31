import { createHash } from 'node:crypto';

const daily = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const tablet = (time24, daysOfWeek = daily) => ({ time24, daysOfWeek, doseLabel: '1 tablet' });
const scheduled = (name, strength, instructions, slots) => ({
  name, strength, instructions, slots, repackable: true, isPrn: false, prnMaxPerDay: 0
});

const samplePrescriptions = new Map([
  ['e64167de03606f579bf399a87f23c95758c470626d37fbc24b90fc38117cfbfa', [
    scheduled('Glycomet 500 SR', '500 mg', 'After breakfast and dinner', [tablet('08:30'), tablet('20:00')]),
    scheduled('Amlokind 5', '5 mg', 'Every morning', [tablet('08:00')]),
    scheduled('Atorva 10', '10 mg', 'At bedtime', [tablet('21:00')]),
    scheduled('Shelcal 500', '500 mg + D3', 'After lunch on Monday, Wednesday, and Friday',
      [tablet('13:00', ['Mon', 'Wed', 'Fri'])])
  ]],
  ['64020d0ccf3a671b4f4ebd05e933bce069e19eced7bdb3968c895b1c7cbe7bb7', [
    scheduled('Glycomet 500 SR', '500 mg', 'Continue morning and evening', [tablet('08:30'), tablet('20:00')]),
    scheduled('Amlokind 10', '10 mg', 'At 8:00 AM', [tablet('08:00')]),
    {
      name: 'Asthalin Inhaler',
      strength: '100 mcg',
      instructions: '2 puffs as needed, maximum 4 per day. Keep in original packaging.',
      repackable: false,
      isPrn: true,
      prnMaxPerDay: 4,
      slots: []
    }
  ]]
]);

export function extractSamplePrescription(file) {
  const comma = file.indexOf(',');
  if (!file.startsWith('data:') || comma < 0) return null;

  const header = file.slice(0, comma);
  const payload = file.slice(comma + 1);
  let contents;
  try {
    contents = header.endsWith(';base64') ? Buffer.from(payload, 'base64') : decodeURIComponent(payload);
  } catch {
    return null;
  }

  const hash = createHash('sha256').update(contents).digest('hex');
  const medicines = samplePrescriptions.get(hash);
  if (!medicines) return null;

  return {
    summary: 'Sample prescription loaded from the local demo. Verify every field before saving the draft.',
    medicines
  };
}

from pathlib import Path
import csv


def split_dataset() -> None:

    input_file = Path('data') / 'raw' / 'online_retail_II.csv'
    out_dir = Path('data') / 'batches'
    out_file1 = out_dir / 'batch_1_2009_2010.csv'
    out_file2 = out_dir / 'batch_2_2010_2011.csv'

    out_dir.mkdir(parents=True,exist_ok=True)

    with (
        open(input_file,mode='r',encoding='UTF-8',newline='') as input_csv,
        open(out_file1,mode='w',encoding='UTF-8',newline='') as output_csv1,
        open(out_file2,mode='w',encoding='UTF-8',newline='') as output_csv2
    ):
        reader = csv.reader(input_csv)
        writer1 = csv.writer(output_csv1,lineterminator='\n')
        writer2 = csv.writer(output_csv2,lineterminator='\n')

        header = next(reader)
        writer1.writerow(header)
        writer2.writerow(header)

        date_col = header.index("InvoiceDate")

        count1 = 0
        count2 = 0

        for row in reader:
            if not row:
                continue
            if row[date_col] < "2010-12-01":
                writer1.writerow(row)
                count1 += 1
            else:
                writer2.writerow(row)
                count2 += 1

    
    print(count1+count2)

    return None


if __name__ == "__main__":
    split_dataset()